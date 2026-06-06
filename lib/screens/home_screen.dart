import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart'; // for Clipboard
import '../models/folder.dart';
import '../models/transaction.dart';
import '../services/file_system_service.dart';
import '../services/storage_settings.dart';
import '../main.dart'; // for themeNotifier
import 'recycle_bin_screen.dart';
import 'transaction_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  
  String? _storagePath;
  List<Folder> _folders = [];
  List<Transaction> _transactions = [];
  String? _selectedFolderId;
  
  // Selection Mode
  final Set<String> _selectedIds = {};
  bool get _isSelectionMode => _selectedIds.isNotEmpty;

  // Totals
  double _totalIncome = 0;
  double _totalExpense = 0;
  double _balance = 0;
  
  bool _isLoading = true;
  final ScrollController _drawerScrollController = ScrollController();
  
  // Search and Sort
  String _searchQuery = '';
  bool _isSearching = false;
  String _sortBy = 'date'; // date, name, amount_in, amount_out
  
  // Calculator
  String _calcDisplay = '0';
  String _calcExpression = '';
  
  // Folder balances for drawer
  Map<String, Map<String, double>> _folderBalances = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initApp();
  }
  
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _drawerScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _initApp() async {
    await FileSystemService.instance.checkPermission();
    _storagePath = await StorageSettings.getStoragePath();
    if (_storagePath != null) {
      // Load last opened folder
      final prefs = await SharedPreferences.getInstance();
      _selectedFolderId = prefs.getString('lastFolderId');
      _refresh();
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _refresh() async {
    if (_storagePath == null) return;
    
    setState(() => _isLoading = true);
    
    final folders = await FileSystemService.instance.getAllFolders();
    final transactions = _selectedFolderId == null
        ? await FileSystemService.instance.getAllTransactions()
        : await FileSystemService.instance.getTransactionsInFolder(_selectedFolderId);
        
    final totals = _selectedFolderId == null
         ? await FileSystemService.instance.getTotals(null)
         : await FileSystemService.instance.getTotals(_selectedFolderId);
    
    // Calculate balances for each folder
    final Map<String, Map<String, double>> folderBalances = {};
    for (var folder in folders) {
      if (folder.id != null) {
        final folderTotals = await FileSystemService.instance.getTotals(folder.id!);
        folderBalances[folder.id!] = folderTotals;
      }
    }

    if (mounted) {
      setState(() {
        _folders = folders;
        _transactions = transactions;
        _totalIncome = totals['income'] ?? 0;
        _totalExpense = totals['expense'] ?? 0;
        _balance = totals['balance'] ?? 0;
        _folderBalances = folderBalances;
        _isLoading = false;
        _selectedIds.clear(); // Clear selection on refresh
      });
    }
  }

  Future<void> _pickStorage() async {
    final status = await FileSystemService.instance.checkPermission();
    if (!status) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permission denied')));
      return;
    }

    String? result = await FilePicker.platform.getDirectoryPath();
    if (result != null) {
      await StorageSettings.setStoragePath(result);
      setState(() {
        _storagePath = result;
      });
      _refresh();
    }
  }

  void _showAddDialog() async {
    if (_storagePath == null) {
      _pickStorage();
      return;
    }
    
    final newTx = await showDialog<Transaction>(
      context: context,
      builder: (context) => TransactionDialog(
        category: _selectedFolderId ?? 'Default',
      ),
    );
    
    if (newTx != null) {
      await FileSystemService.instance.createTransaction(newTx);
      _refresh();
    }
  }

  void _showEditDialog(Transaction tx) async {
    final updatedTx = await showDialog<Transaction>(
      context: context,
      builder: (context) => TransactionDialog(
        transaction: tx,
        category: tx.category,
      ),
    );
    
    if (updatedTx != null) {
      await FileSystemService.instance.updateTransaction(updatedTx);
      _refresh();
    }
  }
  
  void _deleteSelectedTransactions() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${_selectedIds.length} items?'),
        content: const Text('They will be moved to the Recycle Bin.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true) {
      for (var id in _selectedIds) {
        final tx = _transactions.firstWhere((t) => t.id == id);
        await FileSystemService.instance.deleteTransaction(tx);
      }
      _refresh();
    }
  }

  void _onTransactionTap(Transaction tx) {
    if (_isSelectionMode) {
      _toggleSelection(tx.id!);
    } else {
      _showEditDialog(tx);
    }
  }

  void _onTransactionLongPress(Transaction tx) {
    _toggleSelection(tx.id!);
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _createFolder() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New Folder'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'Folder Name'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              if (controller.text.isNotEmpty) {
                final newFolder = Folder(name: controller.text, createdAt: DateTime.now());
                await FileSystemService.instance.createFolder(newFolder);
                Navigator.pop(context); // Close dialog first
                setState(() {
                   _selectedFolderId = newFolder.name; // Auto-select new folder
                   _searchQuery = ''; // Clear search if any
                });
                _refresh();
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  List<Transaction> _getFilteredAndSortedTransactions() {
    var filtered = _transactions.where((tx) {
      if (tx.ignore || (tx.description == 'dummy' && tx.amount == 0)) return false;
      if (_searchQuery.isEmpty) return true;
      return tx.description.toLowerCase().contains(_searchQuery.toLowerCase()) ||
             tx.note.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    switch (_sortBy) {
      case 'name':
        filtered.sort((a, b) => a.description.compareTo(b.description));
        break;
      case 'amount_in':
        filtered.sort((a, b) {
          if (a.type == TransactionType.income && b.type != TransactionType.income) return -1;
          if (a.type != TransactionType.income && b.type == TransactionType.income) return 1;
          return b.amount.compareTo(a.amount);
        });
        break;
      case 'amount_out':
        filtered.sort((a, b) {
          if (a.type == TransactionType.expense && b.type != TransactionType.expense) return -1;
          if (a.type != TransactionType.expense && b.type == TransactionType.expense) return 1;
          return b.amount.compareTo(a.amount);
        });
        break;
      case 'date':
      default:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
    }

    return filtered;
  }

  void _showSortDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sort By'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String>(
              title: const Text('Date'),
              value: 'date',
              groupValue: _sortBy,
              onChanged: (value) {
                setState(() => _sortBy = value!);
                Navigator.pop(context);
              },
            ),
            RadioListTile<String>(
              title: const Text('Name'),
              value: 'name',
              groupValue: _sortBy,
              onChanged: (value) {
                setState(() => _sortBy = value!);
                Navigator.pop(context);
              },
            ),
            RadioListTile<String>(
              title: const Text('Money In'),
              value: 'amount_in',
              groupValue: _sortBy,
              onChanged: (value) {
                setState(() => _sortBy = value!);
                Navigator.pop(context);
              },
            ),
            RadioListTile<String>(
              title: const Text('Money Out'),
              value: 'amount_out',
              groupValue: _sortBy,
              onChanged: (value) {
                setState(() => _sortBy = value!);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showSearchDialog() {
    final controller = TextEditingController(text: _searchQuery);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Search'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'Search transactions...'),
          autofocus: true,
          onChanged: (value) => setState(() => _searchQuery = value),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _searchQuery = '');
              Navigator.pop(context);
            },
            child: const Text('Clear'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  void _showCalculator() {
    showDialog(
      context: context,
      builder: (context) => _CalculatorDialog(
        onCopy: (value) {
          // Copy to clipboard functionality would go here
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Copied: $value')),
          );
        },
      ),
    );
  }

  void _onFolderLongPress(Folder folder) {
    if (folder.name == 'Default') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot edit Default folder')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.edit),
            title: const Text('Rename'),
            onTap: () {
              Navigator.pop(context);
              _renameFolder(folder);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete, color: Colors.red),
            title: const Text('Delete', style: TextStyle(color: Colors.red)),
            onTap: () {
              Navigator.pop(context);
              _deleteFolder(folder);
            },
          ),
        ],
      ),
    );
  }

  void _renameFolder(Folder folder) {
    final controller = TextEditingController(text: folder.name);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename Folder'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'New Name'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              if (controller.text.isNotEmpty && controller.text != folder.name) {
                await FileSystemService.instance.updateFolder(folder, controller.text);
                _refresh();
                Navigator.pop(context);
              }
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );
  }

  void _deleteFolder(Folder folder) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${folder.name}"?'),
        content: const Text('All transactions in this folder will be moved to the Recycle Bin.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true), 
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await FileSystemService.instance.deleteFolder(folder.name);
      if (_selectedFolderId == folder.name) {
        setState(() => _selectedFolderId = null);
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('lastFolderId');
      }
      _refresh();
    }
  }

  void _shareTransactions() {
    final transactions = _getFilteredAndSortedTransactions();
    if (transactions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No transactions to share')),
      );
      return;
    }

    final buffer = StringBuffer();
    buffer.writeln('Expense Tracker Report');
    buffer.writeln('----------------------');
    
    for (var tx in transactions) {
      final date = DateFormat('yyyy-MM-dd').format(tx.createdAt);
      final type = tx.type == TransactionType.income ? 'IN' : 'OUT';
      buffer.writeln('$date | $type | ${tx.description} | ${_formatAmount(tx.amount)} | ${tx.category}');
    }
    
    buffer.writeln('----------------------');
    buffer.writeln('Total Income: ${_formatAmount(_totalIncome)}');
    buffer.writeln('Total Expense: ${_formatAmount(_totalExpense)}');
    buffer.writeln('Balance: ${_formatAmount(_balance)}');

    Share.share(buffer.toString());
  }

  void _copyTransaction(Transaction tx) {
    Clipboard.setData(ClipboardData(text: '${tx.description}: ${_formatAmount(tx.amount)}'));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied to clipboard')),
    );
  }

  void _moveTransaction(Transaction tx) {
    showDialog(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Move to Folder'),
        children: _folders.where((f) => f.name != tx.category).map((folder) {
          return SimpleDialogOption(
            onPressed: () async {
              Navigator.pop(context);
              final updatedTx = tx.copyWith(category: folder.name);
              await FileSystemService.instance.updateTransaction(updatedTx);
              _refresh();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Text(folder.name, style: const TextStyle(fontSize: 16)),
            ),
          );
        }).toList(),
      ),
    );
  }

  void _deleteTransaction(Transaction tx) async {
    final curTx = tx; // Capture for closure
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Transaction'),
        content: Text('Are you sure you want to delete "${curTx.description}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
       await FileSystemService.instance.deleteTransaction(curTx);
       _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_storagePath == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_open, size: 64, color: Colors.grey),
              const SizedBox(height: 16),
              const Text('Select a folder to store your expenses', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _pickStorage,
                icon: const Icon(Icons.folder),
                label: const Text('Select Storage Folder'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        leading: _isSelectionMode 
          ? IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _selectedIds.clear()),
            )
          : null,
        title: _isSelectionMode 
          ? Text('${_selectedIds.length} Selected')
          : _isSearching
              ? TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Search transactions...',
                    border: InputBorder.none,
                    hintStyle: TextStyle(color: Colors.white70),
                  ),
                  style: const TextStyle(color: Colors.white),
                  onChanged: (value) => setState(() => _searchQuery = value),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(_selectedFolderId == null ? 'All Transactions' : _selectedFolderId!),
                ),
        actions: [
          if (_isSelectionMode) ...[
            IconButton(
              icon: const Icon(Icons.select_all),
              onPressed: () {
                setState(() {
                  if (_selectedIds.length == _getFilteredAndSortedTransactions().length) {
                    _selectedIds.clear();
                  } else {
                    _selectedIds.clear();
                    for (var tx in _getFilteredAndSortedTransactions()) {
                      if (tx.id != null) _selectedIds.add(tx.id!);
                    }
                  }
                });
              },
              tooltip: 'Select All',
            ),
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: _deleteSelectedTransactions,
            ),
          ]
          else ...[
            IconButton(
              icon: _isSearching ? const Icon(Icons.close) : const Icon(Icons.search),
              onPressed: () => setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) _searchQuery = '';
              }),
              tooltip: _isSearching ? 'Close Search' : 'Search',
            ),
            IconButton(
              icon: const Icon(Icons.share),
              onPressed: _shareTransactions,
              tooltip: 'Share',
            ),

            IconButton(
              icon: const Icon(Icons.sort),
              onPressed: _showSortDialog,
              tooltip: 'Sort',
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _refresh,
              tooltip: 'Refresh',
            ),
          ],
        ],
      ),
      drawer: _isSelectionMode ? null : Drawer(
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 16,
                bottom: 16,
                left: 16, 
                right: 16
              ),
              color: theme.colorScheme.primaryContainer,
              width: double.infinity,
              child: const Text(
                'Expense Tracker', 
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
              ),
            ),
            // Grid Nav
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: GridView.count(
                shrinkWrap: true,
                crossAxisCount: 4,
                childAspectRatio: 1.0,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildGridItem(
                    icon: Icons.dashboard, 
                    label: 'All Records', 
                    onTap: () async {
                      Navigator.pop(context);
                      setState(() => _selectedFolderId = null);
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.remove('lastFolderId');
                      _refresh();
                    },
                    isSelected: _selectedFolderId == null
                  ),
                  _buildGridItem(
                    icon: Icons.delete_outline, 
                    label: 'Bin', 
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const RecycleBinScreen()),
                      ).then((_) => _refresh());
                    }
                  ),
                  _buildGridItem(
                    icon: Icons.folder, 
                    label: 'Storage', 
                    onTap: () {
                      Navigator.pop(context);
                      _pickStorage();
                    }
                  ),
                  _buildGridItem(
                    icon: isDark ? Icons.light_mode : Icons.dark_mode, 
                    label: isDark ? 'Light' : 'Dark', 
                    onTap: () {
                      themeNotifier.value = isDark ? ThemeMode.light : ThemeMode.dark;
                    }
                  ),
                ],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                   Text('FOLDERS', style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.bold)),
                   IconButton(
                     icon: const Icon(Icons.create_new_folder),
                     onPressed: () {
                       Navigator.pop(context);
                       _createFolder();
                     },
                     tooltip: 'New Folder',
                   )
                ],
              ),
            ),
            Expanded(
              child: Scrollbar(
                controller: _drawerScrollController,
                thumbVisibility: true,
                child: ListView.builder(
                  controller: _drawerScrollController,
                  itemCount: _folders.length,
                  itemBuilder: (context, index) {
                    final folder = _folders[index];
                    final isSelected = _selectedFolderId == folder.id;
                    final balance = _folderBalances[folder.id]?['balance'] ?? 0;
                    return ListTile(
                      leading: Icon(Icons.folder, color: isSelected ? theme.colorScheme.primary : Colors.amber),
                      title: Text(folder.name, style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                      subtitle: Text(
                        '₹ ${_formatAmount(balance.abs())}',
                        style: TextStyle(
                          color: balance >= 0 ? Colors.green : Colors.red,
                          fontWeight: FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                      selected: isSelected,
                       selectedColor: theme.colorScheme.primary,
                      selectedTileColor: theme.colorScheme.primaryContainer.withOpacity(0.3),
                      onTap: () async {
                        Navigator.pop(context);
                        setState(() => _selectedFolderId = folder.id);
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setString('lastFolderId', folder.id ?? '');
                        _refresh();
                      },
                      onLongPress: () => _onFolderLongPress(folder),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator()) 
        : Column(
          children: [
            // Summary Card
            Card(
              margin: const EdgeInsets.all(16),
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(child: _buildSummaryItem('In', _totalIncome, Colors.green)),
                    Expanded(child: _buildSummaryItem('Out', _totalExpense, Colors.red)),
                    Expanded(child: _buildSummaryItem('Balance', _balance, _balance >= 0 ? Colors.green : Colors.red)),
                  ],
                ),
              ),
            ),
            // Transaction List
            Expanded(
              child: _getFilteredAndSortedTransactions().isEmpty
                ? const Center(child: Text('No transactions found'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _getFilteredAndSortedTransactions().length,
                    itemBuilder: (context, index) {
                      final tx = _getFilteredAndSortedTransactions()[index];
                      final isSelected = _selectedIds.contains(tx.id);
                      
                      // Get folder name
                      String folderName = '';
                      if (_selectedFolderId == null) {
                        final folder = _folders.firstWhere(
                          (f) => f.id == tx.category,
                          orElse: () => Folder(name: 'Default', createdAt: DateTime.now()),
                        );
                        folderName = folder.name;
                      }
                      
                      Color iconColor;
                      IconData icon;
                      Color amountColor;
                      
                      switch (tx.type) {
                        case TransactionType.income:
                          iconColor = Colors.green;
                          icon = Icons.arrow_circle_up; 
                          amountColor = Colors.green;
                          break;
                        case TransactionType.expense:
                          iconColor = Colors.red;
                          icon = Icons.arrow_circle_down;
                          amountColor = Colors.red;
                          break;
                        case TransactionType.neutral:
                          iconColor = Colors.grey;
                          icon = Icons.remove_circle_outline;
                          amountColor = Colors.grey;
                          break;
                      }

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          leading: CircleAvatar(
                            radius: 24,
                            backgroundColor: iconColor.withOpacity(0.15),
                            child: Icon(icon, color: iconColor, size: 24),
                          ),
                          title: Text(
                            tx.description,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    DateFormat('d MMM').format(tx.createdAt),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                  if (folderName.isNotEmpty) ...[
                                    const Text(' • ', style: TextStyle(color: Colors.grey)),
                                    Text(
                                      folderName,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (tx.note.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  tx.note,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey.shade700,
                                    fontStyle: FontStyle.italic,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isSelected)
                                const Padding(
                                  padding: EdgeInsets.only(right: 8.0),
                                  child: Icon(Icons.check_circle, color: Colors.blue),
                                )
                              else
                                Text(
                                  '₹ ${_formatAmount(tx.amount)}',
                                  style: TextStyle(
                                    color: amountColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              if (!isSelected) // Hide menu in selection mode to avoid clutter/confusion
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert),
                                  onSelected: (value) {
                                    switch (value) {
                                      case 'copy': _copyTransaction(tx); break;
                                      case 'move': _moveTransaction(tx); break;
                                      case 'delete': _deleteTransaction(tx); break;
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(
                                      value: 'copy',
                                      child: Row(children: [Icon(Icons.copy, size: 20), SizedBox(width: 8), Text('Copy')]),
                                    ),
                                    const PopupMenuItem(
                                      value: 'move',
                                      child: Row(children: [Icon(Icons.drive_file_move, size: 20), SizedBox(width: 8), Text('Move')]),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Row(children: [Icon(Icons.delete, size: 20, color: Colors.red), SizedBox(width: 8), Text('Delete', style: TextStyle(color: Colors.red))]),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          onTap: () => _onTransactionTap(tx),
                          onLongPress: () => _onTransactionLongPress(tx),
                        ),
                      );
                    },
                  ),
            ),
          ],
        ),
      floatingActionButton: _isSelectionMode 
        ? null
        : Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FloatingActionButton.small(
                heroTag: 'menu',
                onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                child: const Icon(Icons.menu),
                tooltip: 'Menu',
              ),
              const SizedBox(height: 12),
              FloatingActionButton.small(
                heroTag: 'add',
                onPressed: _showAddDialog,
                child: const Icon(Icons.add),
              ),
              const SizedBox(height: 12),
              FloatingActionButton.small(
                heroTag: 'calculator',
                onPressed: _showCalculator,
                child: const Icon(Icons.calculate),
                tooltip: 'Calculator',
              ),
            ],
          ),
    );
  }

  String _formatAmount(double amount) {
    final formatter = NumberFormat('#,##,###');
    return formatter.format(amount.round());
  }

  Widget _buildSummaryItem(String label, double amount, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '₹ ${_formatAmount(amount)}', 
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color)
          ),
        ),
      ],
    );
  }

  Widget _buildGridItem({
    required IconData icon, 
    required String label, 
    required VoidCallback onTap, 
    bool isSelected = false
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isSelected 
                  ? Theme.of(context).colorScheme.primaryContainer 
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: isSelected ? Theme.of(context).colorScheme.primary : null),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

// Calculator Dialog Widget
class _CalculatorDialog extends StatefulWidget {
  final Function(String) onCopy;

  const _CalculatorDialog({required this.onCopy});

  @override
  State<_CalculatorDialog> createState() => _CalculatorDialogState();
}

class _CalculatorDialogState extends State<_CalculatorDialog> {
  String _display = '0';
  String _expression = '';
  double? _firstOperand;
  String? _operator;

  void _onButtonPressed(String value) {
    setState(() {
      if (value == 'C') {
        _display = '0';
        _expression = '';
        _firstOperand = null;
        _operator = null;
      } else if (value == '⌫') {
        // Backspace
        if (_display.length > 1) {
          _display = _display.substring(0, _display.length - 1);
        } else {
          _display = '0';
        }
      } else if (value == '±') {
        // Toggle sign
        final num = double.tryParse(_display);
        if (num != null && num != 0) {
          _display = (-num).toString();
        }
      } else if (value == '%') {
        // Percent
        final num = double.tryParse(_display);
        if (num != null) {
          _display = (num / 100).toString();
        }
      } else if (value == '.') {
        // Decimal point
        if (!_display.contains('.')) {
          _display += '.';
        }
      } else if (value == '=') {
        if (_firstOperand != null && _operator != null && _display != '0') {
          final secondOperand = double.tryParse(_display) ?? 0;
          double result = 0;
          switch (_operator) {
            case '+':
              result = _firstOperand! + secondOperand;
              break;
            case '-':
              result = _firstOperand! - secondOperand;
              break;
            case '×':
              result = _firstOperand! * secondOperand;
              break;
            case '÷':
              result = secondOperand != 0 ? _firstOperand! / secondOperand : 0;
              break;
          }
          _display = result.toString();
          _expression = '';
          _firstOperand = null;
          _operator = null;
        }
      } else if (['+', '-', '×', '÷'].contains(value)) {
        _firstOperand = double.tryParse(_display) ?? 0;
        _operator = value;
        _expression = '$_display $value ';
        _display = '0';
      } else {
        if (_display == '0') {
          _display = value;
        } else {
          _display += value;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Container(
        padding: const EdgeInsets.all(20.0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Calculator', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    widget.onCopy(_display);
                    Navigator.pop(context);
                  },
                  tooltip: 'Copy Result',
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_expression.isNotEmpty)
                    Text(_expression, style: TextStyle(fontSize: 16, color: Colors.grey.shade600)),
                  Text(
                    _display,
                    style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Modern circular button layout
            Column(
              children: [
                // Row 1: AC, Backspace, +/-, ÷
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildCalcButton('AC', isFunction: true, color: const Color(0xFFE8EAF6)),
                    _buildCalcButton('⌫', isFunction: true, color: const Color(0xFFE8EAF6)),
                    _buildCalcButton('+/-', isFunction: true, color: const Color(0xFFE8EAF6)),
                    _buildCalcButton('÷', isOperator: true),
                  ],
                ),
                const SizedBox(height: 12),
                // Row 2: 7, 8, 9, ×
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildCalcButton('7'),
                    _buildCalcButton('8'),
                    _buildCalcButton('9'),
                    _buildCalcButton('×', isOperator: true),
                  ],
                ),
                const SizedBox(height: 12),
                // Row 3: 4, 5, 6, -
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildCalcButton('4'),
                    _buildCalcButton('5'),
                    _buildCalcButton('6'),
                    _buildCalcButton('-', isOperator: true),
                  ],
                ),
                const SizedBox(height: 12),
                // Row 4: 1, 2, 3, +
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildCalcButton('1'),
                    _buildCalcButton('2'),
                    _buildCalcButton('3'),
                    _buildCalcButton('+', isOperator: true),
                  ],
                ),
                const SizedBox(height: 12),
                // Row 5: %, 0, ., =
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildCalcButton('%'),
                    _buildCalcButton('0'),
                    _buildCalcButton('.'),
                    _buildCalcButton('=', isEquals: true),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalcButton(String label, {bool isOperator = false, bool isFunction = false, bool isEquals = false, Color? color}) {
    Color bgColor;
    Color textColor;
    
    if (color != null) {
      bgColor = color;
      textColor = const Color(0xFF5C6BC0);
    } else if (isEquals) {
      bgColor = const Color(0xFF5C6BC0);
      textColor = Colors.white;
    } else if (isOperator) {
      bgColor = const Color(0xFFE8EAF6);
      textColor = const Color(0xFF5C6BC0);
    } else {
      bgColor = Colors.grey.shade100;
      textColor = Colors.black87;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onButtonPressed(label == 'AC' ? 'C' : label == '+/-' ? '±' : label),
        borderRadius: BorderRadius.circular(35),
        splashColor: textColor.withOpacity(0.3),
        highlightColor: textColor.withOpacity(0.1),
        child: Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: label == '⌫' ? 20 : 24,
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
