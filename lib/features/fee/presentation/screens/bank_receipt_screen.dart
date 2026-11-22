import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/demo/demo_mode.dart';
import '../../../../core/network/supabase_client.dart';
import '../../../../core/services/report_export_service.dart';
import '../../../../core/widgets/main_wrapper.dart';

class BankReceiptScreen extends StatefulWidget {
  final Map<String, dynamic> fee;
  final String studentName;
  final String studentClass;
  final String schoolName;
  final double balance;

  const BankReceiptScreen({
    super.key,
    required this.fee,
    required this.studentName,
    required this.studentClass,
    required this.schoolName,
    required this.balance,
  });

  @override
  State<BankReceiptScreen> createState() => _BankReceiptScreenState();
}

class _BankReceiptScreenState extends State<BankReceiptScreen> {
  final _client = SupabaseConfig.client;
  final _amountController = TextEditingController();
  bool _loading = true;
  bool _working = false;
  List<Map<String, dynamic>> _banks = [];
  Map<String, dynamic>? _bank;

  String get _challanNo => 'HADI-${widget.fee['fee_month'] ?? 'FEE'}-${widget.fee['student_id']}-${widget.fee['id']}';

  @override
  void initState() {
    super.initState();
    _amountController.text = widget.balance.toStringAsFixed(0);
    _loadBanks();
  }

  @override
  void dispose() { _amountController.dispose(); super.dispose(); }

  Future<void> _loadBanks() async {
    if (DemoMode.enabled) {
      setState(() {
        _banks = DemoStore.rows('bank_accounts');
        _bank = _banks.where((b) => b['is_default'] == true).firstOrNull ?? _banks.firstOrNull;
        _loading = false;
      });
      return;
    }
    try {
      final uid = _client.auth.currentUser?.id;
      final profile = await _client.from('profiles').select('school_id').eq('id', uid ?? '').maybeSingle();
      final schoolId = (profile?['school_id'] as num?)?.toInt();
      final data = await _client.from('bank_accounts').select().eq('school_id', schoolId ?? 0).order('is_default', ascending: false);
      if (!mounted) return;
      setState(() {
        _banks = List<Map<String, dynamic>>.from(data as List);
        _bank = _banks.firstOrNull;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Bank accounts load failed: $e');
    }
  }

  Future<void> _collect() async {
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    if (_bank == null || amount <= 0) return;
    setState(() => _working = true);
    try {
      if (DemoMode.enabled) {
        final today = DateTime.now().toIso8601String().substring(0, 10);
        DemoStore.insert('fee_payments', {
          'school_id': DemoMode.schoolId,
          'student_fee_id': widget.fee['id'],
          'student_id': widget.fee['student_id'],
          'amount': amount,
          'payment_date': today,
          'status': 'paid',
          'payment_method': 'bank',
          'bank_name': _bank!['bank_name'],
          'receipt_number': _challanNo,
        });
        if (amount >= widget.balance) {
          DemoStore.update('student_fees', widget.fee['id'], {'status': 'paid'});
        }
      } else {
        await _client.rpc('record_fee_payment', params: {
          'p_student_fee_id': widget.fee['id'],
          'p_amount': amount,
          'p_payment_method': 'bank',
          'p_notes': 'Bank: ${_bank!['bank_name']} / Challan $_challanNo',
        });
      }
      _message('Fee collected. Receipt: $_challanNo');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _message('Collect failed: $e');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _printPdf() async {
    if (_bank == null) return;
    try {
      final file = await ReportExportService.exportPdf(
        title: 'Bank Fee Receipt — $_challanNo',
        schoolName: widget.schoolName,
        headers: const ['Field', 'Detail'],
        rows: [
          ['Challan No.', _challanNo],
          ['Bank', '${_bank!['bank_name'] ?? ''}'],
          ['Account Title', '${_bank!['account_title'] ?? ''}'],
          ['Account Number', '${_bank!['account_number'] ?? ''}'],
          ['IBAN', '${_bank!['iban'] ?? ''}'],
          ['Branch', '${_bank!['branch'] ?? ''}'],
          ['Student', widget.studentName],
          ['Class', widget.studentClass],
          ['Fee Month', '${widget.fee['fee_month'] ?? '-'}'],
          ['Due Date', '${widget.fee['due_date'] ?? '-'}'],
          ['Amount', 'Rs. ${_amountController.text.trim()}'],
          ['Copies', 'Bank Copy / School Copy / Student Copy'],
        ],
      );
      await ReportExportService.shareFile(file, subject: 'Bank Fee Receipt $_challanNo');
    } catch (e) {
      _message('Print failed: $e');
    }
  }

  void _message(String text) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text))); }

  @override
  Widget build(BuildContext context) => MainWrapper(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            const Text('Bank Fee Receipt', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('Bank-style challan — data bhar kar fee collect karein.', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 18),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
            else if (_banks.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(24), child: Text('Pehle Settings → Bank Accounts mein bank account add karein, phir receipt banegi.')))
            else ...[
              DropdownButtonFormField<Map<String, dynamic>>(
                initialValue: _bank,
                decoration: const InputDecoration(labelText: 'Bank select karein'),
                items: _banks.map((b) => DropdownMenuItem(value: b, child: Text('${b['bank_name']} — ${b['account_number']}'))).toList(),
                onChanged: (v) => setState(() => _bank = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Fee amount', prefixText: 'Rs. '),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 18),
              _copy('BANK COPY'),
              const SizedBox(height: 10),
              _copy('SCHOOL COPY'),
              const SizedBox(height: 10),
              _copy('STUDENT COPY'),
              const SizedBox(height: 18),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: _working ? null : _collect, icon: const Icon(Icons.payments_rounded), label: const Text('Collect Fee')),
                OutlinedButton.icon(onPressed: _working ? null : _printPdf, icon: const Icon(Icons.print_rounded), label: const Text('Print / Share PDF')),
              ]),
            ],
          ],
        ),
      );

  Widget _copy(String label) {
    final bank = _bank!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.primary.withValues(alpha: .5)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(widget.schoolName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)), child: Text(label, style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w800))),
        ]),
        const Divider(),
        _line('Challan No.', _challanNo),
        _line('Bank', '${bank['bank_name'] ?? ''}'),
        _line('Account Title', '${bank['account_title'] ?? ''}'),
        _line('Account No.', '${bank['account_number'] ?? ''}'),
        if ('${bank['iban'] ?? ''}'.isNotEmpty) _line('IBAN', '${bank['iban']}'),
        if ('${bank['branch'] ?? ''}'.isNotEmpty) _line('Branch', '${bank['branch']}'),
        _line('Student', widget.studentName),
        _line('Class', widget.studentClass),
        _line('Fee Month', '${widget.fee['fee_month'] ?? '-'}'),
        _line('Due Date', '${widget.fee['due_date'] ?? '-'}'),
        _line('Amount', 'Rs. ${_amountController.text.trim().isEmpty ? '0' : _amountController.text.trim()}'),
        const SizedBox(height: 8),
        const Row(children: [
          Expanded(child: Text('Depositor Sign: __________', style: TextStyle(fontSize: 11))),
          Text('Bank Stamp: __________', style: TextStyle(fontSize: 11)),
        ]),
      ]),
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
        ]),
      );
}
