import 'package:flutter/material.dart';

import '../../core/links.dart';
import '../../core/theme.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({this.customer = true, super.key});

  /// Las preguntas comunes son del cliente; el motorista solo ve el contacto.
  final bool customer;

  static const _questions = {
    'Mi pedido no llega':
        'Abrilo en Mis pedidos para ver por dónde va. Si se tarda más de lo normal, escribinos con el número del pedido.',
    'Quiero cancelar mi pedido':
        'Podés cancelarlo desde el seguimiento mientras el restaurante no lo haya aceptado. Si ya lo aceptó, escribinos.',
    'Llegó incompleto o equivocado':
        'Escribinos con el número del pedido y contanos qué pasó. Si podés, mandá una foto.',
    '¿Para qué es el PIN de entrega?':
        'Son 6 números que ves en tu pedido. Dáselos al motorista cuando ya tengas tu comida: así confirma que te la entregó.',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.fill,
    appBar: AppBar(title: const Text('Centro de ayuda')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
            decoration: BoxDecoration(
              color: AppTheme.brandNavy,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  customer ? '¿Qué pasó con tu pedido?' : '¿Necesitás ayuda?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.4,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Si es por un pedido, poné el número.',
                  style: TextStyle(color: Color(0xFFC9D6DB), fontSize: 14),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => openLink(
                    context,
                    Uri(
                      scheme: 'mailto',
                      path: supportEmail,
                      query:
                          'subject=${Uri.encodeComponent('Ayuda con ToroGo')}',
                    ),
                    failure: 'Escribinos a $supportEmail.',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.brandYellow,
                    foregroundColor: AppTheme.ink,
                    minimumSize: const Size.fromHeight(54),
                  ),
                  icon: const Icon(Icons.mail_outline_rounded, size: 22),
                  label: const Text('Mandar un correo'),
                ),
                const SizedBox(height: 12),
                const SelectableText(
                  supportEmail,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
              ],
            ),
          ),
          if (customer) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(6, 20, 6, 8),
              child: Text(
                'PREGUNTAS COMUNES',
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: .6,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.inkMuted,
                ),
              ),
            ),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (index, question)
                      in _questions.entries.indexed) ...[
                    if (index > 0) const Divider(indent: 16, endIndent: 16),
                    ExpansionTile(
                      shape: const Border(),
                      iconColor: AppTheme.inkMuted,
                      collapsedIconColor: AppTheme.inkMuted,
                      textColor: AppTheme.ink,
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      title: Text(
                        question.key,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      children: [
                        Text(
                          question.value,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
