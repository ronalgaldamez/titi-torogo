import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/auth_storage.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import 'order_chat_repository.dart';

class OrderReportScreen extends StatefulWidget {
  const OrderReportScreen({
    required this.orderId,
    required this.reportedId,
    required this.name,
    super.key,
  });

  final int orderId;
  final int reportedId;
  final String name;

  @override
  State<OrderReportScreen> createState() => _OrderReportScreenState();
}

class _OrderReportScreenState extends State<OrderReportScreen> {
  static const _reasons = {
    'harassment': 'Me acosó o me faltó al respeto',
    'personal_data': 'Me pidió mi número u otros datos',
    'threat': 'Me amenazó o me sentí en peligro',
    'other': 'Otro problema',
  };

  final _details = TextEditingController();
  String? _reason;
  bool _sending = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final api = await Session(AuthStorage()).client();
      await OrderChatRepository(api).report(
        widget.orderId,
        reportedId: widget.reportedId,
        reason: _reason!,
        details: _details.text.trim(),
      );
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Recibimos tu reporte. Lo vamos a revisar.'),
        ),
      );
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Reportar')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                Text(
                  '¿Qué pasó con ${widget.name.split(' ').first}?',
                  style: const TextStyle(
                    fontSize: 28,
                    height: 1.2,
                    letterSpacing: -.7,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'ToroGo va a leer este chat. No le avisamos a la otra persona que la reportaste.',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    color: AppTheme.inkMuted,
                  ),
                ),
                const SizedBox(height: 12),
                RadioGroup<String>(
                  groupValue: _reason,
                  onChanged: (value) => setState(() => _reason = value),
                  child: Column(
                    children: [
                      for (final reason in _reasons.entries)
                        RadioListTile<String>(
                          value: reason.key,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: AppTheme.coral,
                          title: Text(
                            reason.value,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Contanos más (opcional)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _details,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Lo que nos ayude a entender',
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.categoryTints[1],
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'Si estás en peligro, llamá al 911.',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: FilledButton(
              onPressed: _reason == null || _sending ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: Text(_sending ? 'Enviando…' : 'Enviar reporte'),
            ),
          ),
        ],
      ),
    ),
  );
}
