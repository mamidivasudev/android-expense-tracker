import 'package:intl/intl.dart';

enum TransactionType { income, expense, neutral }

class Transaction {
  final String? id;
  final String category; // formerly folderId
  final String description; // maps to 'name' in JSON
  final double amount;
  final String note;
  final TransactionType type;
  final DateTime createdAt; // maps to 'date' in JSON
  final DateTime updatedAt;
  final bool isDeleted;
  final bool isPinned;
  final bool ignore; // New field for dummy entries

  Transaction({
    this.id,
    required this.category,
    required this.description,
    required this.amount,
    this.note = '',
    required this.type,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
    this.isPinned = false,
    this.ignore = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'category': category,
      'name': description, // JSON uses 'name'
      'amount': amount,
      'note': note,
      'type': type.name, 
      'date': createdAt.toIso8601String(), // JSON uses 'date'
      'updatedAt': updatedAt.toIso8601String(),
      'ignore': ignore, // New field
      // 'isDeleted': isDeleted, // We don't save isDeleted in the main list usually, but for RecycleBin we do.
      // actually, the user sample doesn't show isDeleted, but we likely need it for internal logic if we use recycle bin file.
      // Wait, the user sample provided:
      // {"name":"...","note":"...","amount":...,"type":"Cash In","category":"...","date":"...","ignore":true}
      // It seems they want specific keys.
      // "type" values in sample are "Cash In", "Cash Out". My enum has income, expense.
      // I should map them.
    };
  }

  // Adjusted to match user's sample JSON format more closely while keeping internal structure
  Map<String, dynamic> toJsonMap() {
     String typeStr;
     switch (type) {
       case TransactionType.income: typeStr = 'Cash In'; break;
       case TransactionType.expense: typeStr = 'Cash Out'; break;
       default: typeStr = 'Neutral'; break;
     }

     return {
      'id': id, // Save ID if we have it? User sample doesn't show IDs.
      // If user sample doesn't have IDs, how do we identify transactions?
      // The sample is just a list. Maybe they don't have IDs.
      // Providing IDs is safer for editing/deleting. I will keep ID in my internal logic.
       // The user said: "create in the same json file only ... as my point of view its not folder like its a category like ... sharing a sample json"
       // I should probably follow the sample format for saving.
       'name': description,
       'note': note,
       'amount': amount,
       'type': typeStr,
       'category': category,
       'date': createdAt.toIso8601String(),
       'ignore': ignore,
       if (isPinned) 'isPinned': true,
       // 'isDeleted' is likely handled by moving to another file or just not saving it here? 
       // Existing logic moved deleted to recycle_bin.json. I'll stick to that.
     };
  }
  
  // Update: I will use standard toMap for internal use if needed, but for persistence I need to match the sample.
  // Actually, I should just update toMap to use the keys the user wants, or keep my own provided I can read/write it.
  // The user provided a sample "see in that how it is saving". This implies I SHOULD use that format.
  
  Transaction copyWith({
    String? id,
    String? category,
    String? description,
    double? amount,
    String? note,
    TransactionType? type,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
    bool? isPinned,
    bool? ignore,
  }) {
    return Transaction(
      id: id ?? this.id,
      category: category ?? this.category,
      description: description ?? this.description,
      amount: amount ?? this.amount,
      note: note ?? this.note,
      type: type ?? this.type,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      isPinned: isPinned ?? this.isPinned,
      ignore: ignore ?? this.ignore,
    );
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    // Map 'type' from "Cash In" / "Cash Out"
    TransactionType txType = TransactionType.neutral;
    final rawType = map['type'];
    if (rawType == 'Cash In') txType = TransactionType.income;
    else if (rawType == 'Cash Out') txType = TransactionType.expense;
    else {
      // Fallback to enum names if matches
      try {
         txType = TransactionType.values.firstWhere((e) => e.name == rawType);
      } catch (_) {}
    }

    return Transaction(
      id: map['id'], // might be null if from user sample
      category: map['category'] ?? map['folderId'] ?? 'Default',
      description: map['name'] ?? map['description'] ?? '',
      amount: (map['amount'] ?? 0.0).toDouble(),
      note: map['note'] ?? '',
      type: txType,
      createdAt: DateTime.parse(map['date'] ?? map['createdAt'] ?? DateTime.now().toIso8601String()),
      updatedAt: map['updatedAt'] != null ? DateTime.parse(map['updatedAt']) : DateTime.now(),
      isDeleted: map['isDeleted'] ?? false,
      isPinned: map['isPinned'] ?? false,
      ignore: map['ignore'] ?? false,
    );
  }
}
