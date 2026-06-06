import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/transaction.dart';

class TransactionDialog extends StatefulWidget {
  final Transaction? transaction;
  final String category;

  const TransactionDialog({
    super.key,
    this.transaction,
    required this.category,
  });

  @override
  State<TransactionDialog> createState() => _TransactionDialogState();
}

class _TransactionDialogState extends State<TransactionDialog> {
  late TextEditingController _amountController;
  late TextEditingController _descriptionController;
  late TextEditingController _noteController;
  late TransactionType _type;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.transaction?.amount.toString() ?? '',
    );
    _descriptionController = TextEditingController(
      text: widget.transaction?.description ?? '',
    );
    _noteController = TextEditingController(
      text: widget.transaction?.note ?? '',
    );
    _type = widget.transaction?.type ?? TransactionType.expense;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _save() {
    final amountText = _amountController.text.trim().replaceAll(',', '');
    final description = _descriptionController.text.trim();
    final note = _noteController.text.trim();
    
    if (amountText.isEmpty) return;
    
    final amount = double.tryParse(amountText);
    if (amount == null) return;
    
    final now = DateTime.now();
    final tx = Transaction(
      id: widget.transaction?.id,
      category: widget.category,
      description: description.isEmpty ? 'Untitled' : description,
      amount: amount,
      note: note,
      type: _type,
      createdAt: widget.transaction?.createdAt ?? now,
      updatedAt: now,
      isPinned: widget.transaction?.isPinned ?? false,
    );
    
    Navigator.pop(context, tx);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: const Color(0xFFE8E4F3), // Light purple background
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
           mainAxisSize: MainAxisSize.min,
           crossAxisAlignment: CrossAxisAlignment.stretch,
           children: [
             Text(
               widget.transaction == null ? 'Add Expense' : 'Edit Expense', 
               style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: Colors.black87),
               textAlign: TextAlign.center,
             ),
             const SizedBox(height: 20),
             
             // Description
             Column(
               crossAxisAlignment: CrossAxisAlignment.start,
               children: [
                 const Text(
                   'Description',
                   style: TextStyle(
                     fontSize: 13,
                     color: Color(0xFF7C4DFF),
                     fontWeight: FontWeight.w500,
                   ),
                 ),
                 const SizedBox(height: 6),
                 TextField(
                   controller: _descriptionController,
                   textInputAction: TextInputAction.next,
                   decoration: InputDecoration(
                     prefixIcon: const Icon(Icons.edit, color: Color(0xFF7C4DFF), size: 20),
                     hintText: 'Enter description',
                     filled: true,
                     fillColor: Colors.white,
                     contentPadding: const EdgeInsets.symmetric(vertical: 12),
                     border: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: BorderSide.none,
                     ),
                     enabledBorder: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: const BorderSide(color: Color(0xFF7C4DFF), width: 1.5),
                     ),
                     focusedBorder: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: const BorderSide(color: Color(0xFF7C4DFF), width: 2),
                     ),
                   ),
                   autofocus: true,
                 ),
               ],
             ),
             const SizedBox(height: 14),

             // Amount
             Column(
               crossAxisAlignment: CrossAxisAlignment.start,
               children: [
                 const Row(
                   children: [
                     Icon(Icons.currency_rupee, size: 14, color: Color(0xFF7C4DFF)),
                     SizedBox(width: 4),
                     Text(
                       'Amount',
                       style: TextStyle(
                         fontSize: 13,
                         color: Color(0xFF7C4DFF),
                         fontWeight: FontWeight.w500,
                       ),
                     ),
                   ],
                 ),
                 const SizedBox(height: 6),
                 TextField(
                   controller: _amountController,
                   keyboardType: const TextInputType.numberWithOptions(decimal: true),
                   inputFormatters: [
                      IndianNumberFormatter(),
                   ],
                   textInputAction: TextInputAction.next,
                   style: const TextStyle(fontSize: 16),
                   decoration: InputDecoration(
                     hintText: 'Enter amount',
                     filled: true,
                     fillColor: Colors.white,
                     contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                     border: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: BorderSide.none,
                     ),
                     enabledBorder: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: const BorderSide(color: Color(0xFF7C4DFF), width: 1.5),
                     ),
                     focusedBorder: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: const BorderSide(color: Color(0xFF7C4DFF), width: 2),
                     ),
                   ),
                 ),
               ],
             ),
             const SizedBox(height: 14),

             // Note (Optional)
             Column(
               crossAxisAlignment: CrossAxisAlignment.start,
               children: [
                 const Row(
                   children: [
                     Icon(Icons.subject, size: 14, color: Color(0xFF7C4DFF)),
                     SizedBox(width: 4),
                     Text(
                       'Note (Optional)',
                       style: TextStyle(
                         fontSize: 13,
                         color: Color(0xFF7C4DFF),
                         fontWeight: FontWeight.w500,
                       ),
                     ),
                   ],
                 ),
                 const SizedBox(height: 6),
                 TextField(
                   controller: _noteController,
                   textInputAction: TextInputAction.done,
                   maxLines: 2,
                   decoration: InputDecoration(
                     hintText: 'Add a note',
                     filled: true,
                     fillColor: Colors.white,
                     contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                     border: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: BorderSide.none,
                     ),
                     enabledBorder: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: const BorderSide(color: Color(0xFF7C4DFF), width: 1.5),
                     ),
                     focusedBorder: OutlineInputBorder(
                       borderRadius: BorderRadius.circular(8),
                       borderSide: const BorderSide(color: Color(0xFF7C4DFF), width: 2),
                     ),
                   ),
                 ),
               ],
             ),
             const SizedBox(height: 18),

             // Type Toggle
             Container(
               padding: const EdgeInsets.all(4),
               decoration: BoxDecoration(
                 color: Colors.white,
                 borderRadius: BorderRadius.circular(12),
               ),
               child: Row(
                 children: [
                   Expanded(child: _buildTypeButton('IN', TransactionType.income, Colors.green)),
                   Expanded(child: _buildTypeButton('OUT', TransactionType.expense, Colors.red)),
                   Expanded(child: _buildTypeButton('NA', TransactionType.neutral, Colors.grey)),
                 ],
               ),
             ),
             const SizedBox(height: 20),

             // Buttons
             Row(
               mainAxisAlignment: MainAxisAlignment.spaceBetween,
               children: [
                 TextButton(
                   onPressed: () => Navigator.pop(context),
                   style: TextButton.styleFrom(
                     padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                   ),
                   child: const Text(
                     'Cancel',
                     style: TextStyle(
                       color: Color(0xFF7C4DFF),
                       fontSize: 15,
                       fontWeight: FontWeight.w500,
                     ),
                   ),
                 ),
                 FilledButton(
                   onPressed: _save,
                   style: FilledButton.styleFrom(
                     backgroundColor: const Color(0xFF3F51B5), // Deep indigo/blue
                     padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                   ),
                   child: const Text(
                     'Save',
                     style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                   ),
                 ),
               ],
             ),
           ],
        ),
      ),
    );
  }

  Widget _buildTypeButton(String label, TransactionType value, Color activeColor) {
    final isSelected = _type == value;
    
    Color backgroundColor;
    Color textColor;
    
    if (isSelected) {
      // When selected, show the active color
      backgroundColor = activeColor;
      textColor = Colors.white;
    } else {
      // When not selected, show transparent
      backgroundColor = Colors.transparent;
      textColor = Colors.black54;
    }
    
    return GestureDetector(
      onTap: () => setState(() => _type = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected && value != TransactionType.income 
              ? [BoxShadow(color: Colors.black12, blurRadius: 2)] 
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
           label,
           style: TextStyle(
             color: textColor,
             fontWeight: FontWeight.bold,
             fontSize: 14,
           ),
        ),
      ),
    );
  }
}

// Custom formatter for Indian numbering system with commas
class IndianNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }

    // Remove all commas
    String cleanText = newValue.text.replaceAll(',', '');
    
    // Validate it's a valid number
    if (!RegExp(r'^\d+\.?\d{0,2}$').hasMatch(cleanText)) {
      return oldValue;
    }

    // Split by decimal
    List<String> parts = cleanText.split('.');
    String integerPart = parts[0];
    String? decimalPart = parts.length > 1 ? parts[1] : null;

    // Format integer part with Indian numbering
    String formatted = _formatIndianNumber(integerPart);
    
    // Add decimal part if exists
    if (decimalPart != null) {
      formatted += '.$decimalPart';
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  String _formatIndianNumber(String number) {
    if (number.length <= 3) return number;
    
    String result = '';
    int length = number.length;
    
    // Last 3 digits
    result = number.substring(length - 3);
    int remaining = length - 3;
    
    // Add groups of 2 digits
    while (remaining > 0) {
      int end = remaining;
      int start = remaining > 2 ? remaining - 2 : 0;
      result = number.substring(start, end) + ',' + result;
      remaining = start;
    }
    
    return result;
  }
}
