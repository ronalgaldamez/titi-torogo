import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api_client.dart';
import '../../../core/app_icons.dart';
import '../../../core/auth_storage.dart';
import '../../../core/links.dart';
import '../../../core/push.dart';
import '../../../core/realtime.dart';
import '../../../core/session.dart';
import '../../../core/theme.dart';
import '../../cliente/pedido/order_presentation.dart';
import '../../cliente/pedido/order_repository.dart';
import 'order_chat_repository.dart';
import 'order_report_screen.dart';

/// El chat del pedido, igual para el cliente y para el motorista. Al cerrarse
/// el pedido queda como historial de solo lectura.
class OrderChatScreen extends StatefulWidget {
  const OrderChatScreen({
    required this.orderId,
    required this.isCourier,
    super.key,
  });

  final int orderId;
  final bool isCourier;

  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen>
    with WidgetsBindingObserver {
  final _draft = TextEditingController();
  final _session = Session(AuthStorage());

  OrderChat? _chat;
  String? _error;
  bool _sending = false;
  String? _sendError;

  /// Sube con cada consulta: una respuesta vieja no pisa a una más nueva.
  int _version = 0;

  /// El último mensaje sin confirmar. Reintentarlo usa la misma clave para que
  /// el servidor no lo guarde dos veces.
  ({String body, String key})? _unconfirmed;

  RealtimeWatch? _watch;
  StreamSubscription<Map<String, dynamic>>? _live;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    Push.instance.openChat = widget.orderId;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    unawaited(_listen());
    // El tiempo real es opcional: sin él, los mensajes llegan igual por aquí.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_chat?.isOpen ?? false) unawaited(_load());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Push.instance.openChat = null;
    _poll?.cancel();
    _live?.cancel();
    _watch?.close();
    _draft.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  /// Leer marca como leído: solo cuando la persona de verdad ve esta pantalla.
  bool get _visible {
    final state = WidgetsBinding.instance.lifecycleState;
    return (state == null || state == AppLifecycleState.resumed) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
  }

  Future<void> _listen() async {
    try {
      final watch = await Realtime.instance.watchOrder(widget.orderId);
      if (!mounted) return await watch.close();
      _watch = watch;
      _live = watch.messages.listen((_) => _load());
    } catch (error) {
      debugPrint('Tiempo real: no se pudo escuchar el chat ($error)');
    }
  }

  Future<void> _load() async {
    if (!mounted || _sending || (_chat != null && !_visible)) return;
    final version = ++_version;
    try {
      final chat = await OrderChatRepository(
        await _session.client(),
      ).load(widget.orderId);
      if (mounted && version == _version) {
        setState(() {
          _chat = chat;
          _error = null;
        });
      }
    } on ApiException catch (error) {
      if (!mounted || version != _version) return;
      // Sin señal se conserva lo que ya se leyó; si perdió el acceso, no.
      if (_chat == null || error.statusCode == 404) {
        setState(() {
          _chat = null;
          _error = error.statusCode == 404
              ? 'Este chat ya no está disponible.'
              : error.message;
        });
      }
    }
  }

  Future<void> _send(String text, {bool fromDraft = false}) async {
    final body = text.trim();
    if (body.isEmpty || _sending) return;
    final pending = _unconfirmed?.body == body
        ? _unconfirmed!
        : (body: body, key: OrderRepository.newIdempotencyKey());
    _unconfirmed = pending;
    _version++;
    setState(() {
      _sending = true;
      _sendError = null;
    });
    var failed = false;
    try {
      final chat = await OrderChatRepository(
        await _session.client(),
      ).send(widget.orderId, body: body, key: pending.key);
      _unconfirmed = null;
      if (!mounted) return;
      // Si ya empezó a escribir otro mensaje, no se le borra.
      if (fromDraft && _draft.text == text) _draft.clear();
      setState(() => _chat = chat);
    } on ApiException catch (error) {
      failed = true;
      _sendError = error.statusCode == null
          ? 'No se pudo mandar. Revisá tu conexión y tocá de nuevo.'
          : error.message;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    // Pudo fallar porque el pedido se entregó mientras escribía.
    if (failed) unawaited(_load());
  }

  Future<void> _report() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => OrderReportScreen(
        orderId: widget.orderId,
        reportedId: _chat!.otherId,
        name: _chat!.otherName,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final chat = _chat;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: chat == null
            ? const Text('Chat')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chat.otherName,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Pedido #${widget.orderId} · ${chat.statusLabel}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.inkMuted,
                    ),
                  ),
                ],
              ),
        actions: [
          IconButton(
            onPressed: () => openSupportMail(context, orderId: widget.orderId),
            tooltip: 'Contactar soporte',
            icon: const Icon(AppIcons.help),
          ),
          if (chat != null)
            IconButton(
              onPressed: _report,
              tooltip: 'Reportar a ${chat.otherName}',
              icon: const Icon(AppIcons.flag),
            ),
          const SizedBox(width: 4),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(),
        ),
      ),
      body: SafeArea(
        child: chat == null
            ? Center(
                child: _error == null
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            TextButton(
                              onPressed: _load,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _messages(chat)),
                  if (chat.isOpen) ...[
                    // Aquí y no en un SnackBar, que taparía el botón de enviar.
                    if (_sendError case final error?)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            error,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.coralDeep,
                            ),
                          ),
                        ),
                      ),
                    _QuickReplies(
                      isCourier: widget.isCourier,
                      onSend: _sending ? null : _send,
                    ),
                    _composer(),
                  ] else
                    _closed(),
                ],
              ),
      ),
    );
  }

  Widget _messages(OrderChat chat) {
    final items = [
      if (chat.isOpen) _PrivacyNotice(isCourier: widget.isCourier),
      if (chat.messages.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            chat.isOpen
                ? 'Todavía no hay mensajes.'
                : 'No hay mensajes guardados de este pedido.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.inkMuted),
          ),
        ),
      for (final message in chat.messages) _Bubble(message),
    ];
    // Al revés para que siempre se vea lo último, también con el teclado abierto.
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.separated(
        reverse: true,
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (_, index) => items[items.length - 1 - index],
      ),
    );
  }

  Widget _composer() => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppTheme.line)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: _draft,
            minLines: 1,
            maxLines: 4,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Escribí un mensaje',
              counterText: '',
            ),
          ),
        ),
        const SizedBox(width: 10),
        IconButton.filled(
          onPressed: _sending
              ? null
              : () => _send(_draft.text, fromDraft: true),
          tooltip: 'Enviar',
          style: IconButton.styleFrom(
            backgroundColor: AppTheme.coral,
            foregroundColor: Colors.white,
            minimumSize: const Size.square(56),
          ),
          icon: const Icon(AppIcons.send),
        ),
      ],
    ),
  );

  Widget _closed() => Container(
    padding: const EdgeInsets.all(16),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppTheme.line)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(AppIcons.lock, size: 19, color: AppTheme.inkMuted),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Este chat se cerró con el pedido. Podés leerlo, pero ya no se puede escribir.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: AppTheme.inkMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => openSupportMail(context, orderId: widget.orderId),
          style: FilledButton.styleFrom(backgroundColor: AppTheme.ink),
          icon: const Icon(AppIcons.help, size: 22),
          label: const Text('Contactar soporte'),
        ),
      ],
    ),
  );
}

class _PrivacyNotice extends StatelessWidget {
  const _PrivacyNotice({required this.isCourier});
  final bool isCourier;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.categoryTints[1],
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(AppIcons.lock, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'No compartás tu número ni otros datos. '
            '${isCourier ? '' : 'Dá tu PIN solo cuando tengas la comida. '}'
            'ToroGo puede revisar este chat si hay un reclamo.',
            style: const TextStyle(fontSize: 14, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message);
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.mine;
    final now = DateTime.now();
    final date = message.createdAt;
    final full = OrderPresentation.date(date);
    final time = DateUtils.isSameDay(date, now) ? full.split(' · ').last : full;
    const round = Radius.circular(20);
    const tip = Radius.circular(6);
    return Column(
      crossAxisAlignment: mine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .75,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: mine ? AppTheme.ink : AppTheme.fill,
              borderRadius: BorderRadius.only(
                topLeft: round,
                topRight: round,
                bottomLeft: mine ? round : tip,
                bottomRight: mine ? tip : round,
              ),
            ),
            child: Text(
              message.body,
              style: TextStyle(
                fontSize: 16,
                height: 1.35,
                color: mine ? Colors.white : AppTheme.ink,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          !mine ? time : '$time · ${message.read ? 'Leído' : 'Enviado'}',
          style: const TextStyle(fontSize: 12, color: AppTheme.inkMuted),
        ),
      ],
    );
  }
}

/// Un toque y se manda: el motorista no tiene que escribir en la calle.
class _QuickReplies extends StatelessWidget {
  const _QuickReplies({required this.isCourier, required this.onSend});
  final bool isCourier;
  final ValueChanged<String>? onSend;

  static const _courier = [
    'Ya llegué',
    'Voy en camino',
    'No encuentro la casa',
    'Hay un problema con el pedido',
  ];
  static const _customer = ['Ya salgo', 'Estoy afuera', '¿Por dónde venís?'];

  @override
  Widget build(BuildContext context) {
    if (!isCourier) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Row(
          children: [
            for (final (index, text) in _customer.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onSend == null ? null : () => onSend!(text),
                style: OutlinedButton.styleFrom(
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  textStyle: const TextStyle(
                    fontFamily: AppTheme.font,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(text),
              ),
            ],
          ],
        ),
      );
    }
    Widget button(String text) => Expanded(
      child: OutlinedButton(
        onPressed: onSend == null ? null : () => onSend!(text),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 56),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          textStyle: const TextStyle(
            fontFamily: AppTheme.font,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Un toque y se manda',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.inkMuted,
            ),
          ),
          for (var i = 0; i < _courier.length; i += 2) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                button(_courier[i]),
                const SizedBox(width: 8),
                button(_courier[i + 1]),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
