import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/transaction.dart';
import '../services/file_system_service.dart';

class RecycleBinScreen extends StatefulWidget {
  const RecycleBinScreen({super.key});

  @override
  State<RecycleBinScreen> createState() => _RecycleBinScreenState();
}

class _RecycleBinScreenState extends State<RecycleBinScreen> {
  List<Transaction> _deletedTransactions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDeletedTransactions();
  }

  Future<void> _loadDeletedTransactions() async {
    setState(() => _isLoading = true);
    final txs = await FileSystemService.instance.getDeletedTransactions();
    if (mounted) {
      setState(() {
        _deletedTransactions = txs;
        _isLoading = false;
      });
    }
  }

  Future<void> _restoreTransaction(Transaction tx) async {
    await FileSystemService.instance.restoreTransaction(tx);
    _loadDeletedTransactions();
  }

  Future<void> _emptyBin() async {
    final confirmed = await showDialog<bool>(
      context: context, 
      builder: (context) => AlertDialog(
        title: const Text('Empty Recycle Bin?'),
        content: const Text('This will permanently delete all items.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      )
    );

    if (confirmed == true) {
      await FileSystemService.instance.emptyRecycleBin();
      _loadDeletedTransactions();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recycle Bin'),
        actions: [
          if (_deletedTransactions.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_forever),
              onPressed: _emptyBin,
              tooltip: 'Empty Bin',
            ),
        ],
      ),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator()) 
        : _deletedTransactions.isEmpty
          ? const Center(child: Text('Recycle Bin is empty'))
          : ListView.builder(
              itemCount: _deletedTransactions.length,
              itemBuilder: (context, index) {
                final tx = _deletedTransactions[index];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ListTile(
                    leading: const Icon(Icons.restore_from_trash),
                    title: Text(tx.description),
                    subtitle: Text(DateFormat('MMM d, y h:mm a').format(tx.createdAt)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '₹ ${tx.amount.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: tx.type == TransactionType.income 
                                ? Colors.green 
                                : tx.type == TransactionType.expense 
                                    ? Colors.red 
                                    : Colors.grey,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.restore),
                          onPressed: () => _restoreTransaction(tx),
                          tooltip: 'Restore',
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
