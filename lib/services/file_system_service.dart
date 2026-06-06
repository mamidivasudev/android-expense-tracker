import 'dart:io';
import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import '../models/folder.dart';
import '../models/transaction.dart';
import 'storage_settings.dart';

class FileSystemService {
  static final FileSystemService instance = FileSystemService._init();
  FileSystemService._init();

  static const String expensesFileName = 'expenses.json';
  static const String recycleBinFile = 'recycle_bin.json';

  // In-memory cache
  List<Transaction> _allTransactions = [];
  List<Folder> _folders = [];
  List<Transaction> _deletedTransactions = [];
  bool _initialized = false;

  Future<bool> checkPermission() async {
    if (Platform.isAndroid) {
      if (await Permission.manageExternalStorage.isGranted) return true;
      final status = await Permission.manageExternalStorage.request();
      if (status.isGranted) return true;
      final storage = await Permission.storage.request();
      return storage.isGranted;
    }
    return true;
  }

  Future<String?> get _basePath async => await StorageSettings.getStoragePath();

  Future<void> _ensureInitialized() async {
    await _loadAllData();
    await _loadRecycleBin();
    _initialized = true;
  }

  // --- Core Data Loading ---

  Future<void> _loadAllData() async {
    final base = await _basePath;
    if (base == null) return;

    final file = File(p.join(base, expensesFileName));
    if (!await file.exists()) {
      _allTransactions = [];
      _folders = [];
      return;
    }

    try {
      final content = await file.readAsString();
      final List<dynamic> jsonList = jsonDecode(content);
      _allTransactions = jsonList.map((e) => Transaction.fromMap(e)).toList();
      
      // Derive folders from transactions
      final Set<String> categoryNames = {};
      // categoryNames.add('Default'); // Removed per user request
      
      for (var tx in _allTransactions) {
        if (tx.category.isNotEmpty) {
          categoryNames.add(tx.category);
        }
      }
      
      _folders = categoryNames.map((name) => Folder(
        id: name,
        name: name,
        createdAt: DateTime.now(), // We don't track folder creation time separately anymore
      )).toList();
      
      // Sort folders
      _folders.sort((a, b) {
        if (a.name == 'Default') return -1;
        if (b.name == 'Default') return 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      
    } catch (e) {
      print('Error loading expenses: $e');
      _allTransactions = [];
      _folders = [];
    }
  }

  Future<void> _saveAllData() async {
    final base = await _basePath;
    if (base == null) return;

    final file = File(p.join(base, expensesFileName));
    // Use toJsonMap for the specific format requested
    await file.writeAsString(jsonEncode(_allTransactions.map((e) => e.toJsonMap()).toList()));
  }

  // --- Folder Operations (Category Based) ---

  Future<List<Folder>> getAllFolders() async {
    await _ensureInitialized();
    return _folders;
  }

  Future<void> createFolder(Folder folder) async {
    await _ensureInitialized();
    
    // Check if duplicate
    if (_folders.any((f) => f.name.toLowerCase() == folder.name.toLowerCase())) return;

    // Create a dummy transaction to persist the category
    final dummyTx = Transaction(
      id: '${DateTime.now().millisecondsSinceEpoch}', // Internal ID
      category: folder.name,
      description: 'dummy',
      amount: 0.0,
      type: TransactionType.neutral, // or whatever fits, mapped to 'Cash In' usually in sample but amount 0
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      ignore: true, // Use the ignore flag
    );
    
    _allTransactions.add(dummyTx);
    await _saveAllData();
    await _loadAllData(); // Refresh folders
  }

  Future<void> updateFolder(Folder oldFolder, String newName) async {
    await _ensureInitialized();
    if (oldFolder.name == 'Default') return; // Cannot rename Default

    // Update all transactions with this category
    bool changed = false;
    for (var i = 0; i < _allTransactions.length; i++) {
      if (_allTransactions[i].category == oldFolder.name) {
        _allTransactions[i] = _allTransactions[i].copyWith(category: newName);
        changed = true;
      }
    }
    
    if (changed) {
      await _saveAllData();
      await _loadAllData();
    }
  }

  Future<void> deleteFolder(String folderId) async {
    await _ensureInitialized();
    if (folderId == 'Default') return;

    // Move all transactions in this folder to Recycle Bin (or just delete them?)
    // Usually deleting a folder deletes its content.
    // We will separate "real" transactions from "dummy" ones.
    
    final txsToDelete = _allTransactions.where((tx) => tx.category == folderId && !tx.ignore).toList();
    final dummyToDelete = _allTransactions.where((tx) => tx.category == folderId && tx.ignore).toList();
    
    // Move real txs to recycle bin
    for (var tx in txsToDelete) {
      final deletedTx = tx.copyWith(isDeleted: true);
      _deletedTransactions.add(deletedTx);
    }
    await _saveRecycleBin();
    
    // Remove all from main list
    _allTransactions.removeWhere((tx) => tx.category == folderId);
    
    await _saveAllData();
    await _loadAllData();
  }

  // --- Transaction Operations ---

  Future<List<Transaction>> getAllTransactions() async {
    await _ensureInitialized();
    // Filter out ignored (dummy) transactions
    final visible = _allTransactions.where((tx) => !tx.ignore).toList();
    
    visible.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    
    return visible;
  }

  Future<List<Transaction>> getTransactionsInFolder(String? folderId) async {
    await _ensureInitialized();
    final targetCategory = folderId ?? 'Default';
    
    final visible = _allTransactions.where((tx) => !tx.ignore && tx.category == targetCategory).toList();
    
    visible.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    
    return visible;
  }

  Future<void> createTransaction(Transaction tx) async {
    await _ensureInitialized();
    
    final newTx = tx.id == null 
        ? tx.copyWith(id: '${DateTime.now().millisecondsSinceEpoch}') 
        : tx;
        
    _allTransactions.add(newTx);
    await _saveAllData();
    // reload checks derived folders in case a new category was introduced manually
    await _loadAllData(); 
  }

  Future<void> updateTransaction(Transaction tx) async {
    await _ensureInitialized();
    
    final index = _allTransactions.indexWhere((e) => e.id == tx.id);
    if (index != -1) {
      _allTransactions[index] = tx;
      await _saveAllData();
      await _loadAllData();
    }
  }

  Future<void> deleteTransaction(Transaction tx) async {
    await _ensureInitialized();
    
    _allTransactions.removeWhere((e) => e.id == tx.id);
    await _saveAllData();

    // Add to Recycle Bin
    final deletedTx = tx.copyWith(isDeleted: true);
    _deletedTransactions.add(deletedTx);
    await _saveRecycleBin();
    await _loadAllData();
  }

  Future<Map<String, double>> getTotals(String? folderId) async {
    // If folderId is null, get for all.
    List<Transaction> transactions;
    if (folderId == null) {
      transactions = _allTransactions.where((tx) => !tx.ignore).toList();
    } else {
      transactions = _allTransactions.where((tx) => !tx.ignore && tx.category == folderId).toList();
    }
    
    double income = 0;
    double expense = 0;
    
    for (var tx in transactions) {
      if (tx.type == TransactionType.income) {
        income += tx.amount;
      } else if (tx.type == TransactionType.expense) {
        expense += tx.amount;
      }
    }
    
    return {
      'income': income,
      'expense': expense,
      'balance': income - expense,
    };
  }

  // --- Recycle Bin Operations ---

  Future<void> _loadRecycleBin() async {
     final base = await _basePath;
     if (base == null) return;
     
     final file = File(p.join(base, recycleBinFile));
     if (await file.exists()) {
       try {
         final content = await file.readAsString();
         final List<dynamic> jsonList = jsonDecode(content);
         _deletedTransactions = jsonList.map((e) => Transaction.fromMap(e)).toList();
       } catch (e) {
         print('Error loading recycle bin: $e');
         _deletedTransactions = [];
       }
     }
  }

  Future<void> _saveRecycleBin() async {
    final base = await _basePath;
    if (base == null) return;
    final file = File(p.join(base, recycleBinFile));
    // Recycle bin can use toMap or toJsonMap. Using toJsonMap for consistency.
    await file.writeAsString(jsonEncode(_deletedTransactions.map((e) => e.toJsonMap()).toList()));
  }

  Future<List<Transaction>> getDeletedTransactions() async {
    await _ensureInitialized();
    _deletedTransactions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return _deletedTransactions;
  }

  Future<void> restoreTransaction(Transaction tx) async {
    _deletedTransactions.removeWhere((e) => e.id == tx.id);
    await _saveRecycleBin();

    // Restore to active list
    // Ensure category exists or is default
    final restored = tx.copyWith(isDeleted: false);
    _allTransactions.add(restored);
    await _saveAllData();
    await _loadAllData();
  }

  Future<void> emptyRecycleBin() async {
    _deletedTransactions.clear();
    await _saveRecycleBin();
  }
}
