import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'localization.dart';
import 'shipment_fulfillment.dart';

final class ShipmentConversationScreen extends StatefulWidget {
  const ShipmentConversationScreen({
    required this.orderId,
    required this.shipmentId,
    required this.load,
    required this.send,
    this.scope,
    this.isScopeActive,
    this.embedded = false,
    this.refreshRevision = 0,
    this.messageFieldKey = const ValueKey('vendor-shipment-chat-message'),
    super.key,
  });

  final String orderId;
  final String shipmentId;
  final Future<OrderConversation> Function() load;
  final Future<ChatMessageRecord> Function(
    String conversationId,
    String body,
    String key,
  )
  send;
  final Object? scope;
  final bool Function()? isScopeActive;
  final bool embedded;
  final int refreshRevision;
  final Key messageFieldKey;

  @override
  State<ShipmentConversationScreen> createState() =>
      _ShipmentConversationScreenState();
}

final class _ShipmentConversationScreenState
    extends State<ShipmentConversationScreen>
    with
        WidgetsBindingObserver,
        AutomaticKeepAliveClientMixin<ShipmentConversationScreen> {
  static const _messageByteLimit = 1000;
  final _message = TextEditingController();
  final _keys = <(String, String), String>{};
  OrderConversation? _conversation;
  String? _conversationId;
  Timer? _poll;
  bool _foreground = true;
  bool _loading = false, _sending = false, _refreshAfterSend = false;
  bool _loadFailed = false, _sendUnconfirmed = false;
  bool _draftTooLong = false;
  int _scopeGeneration = 0, _readGeneration = 0;

  @override
  bool get wantKeepAlive => widget.embedded;

  bool get _scopeActive => widget.isScopeActive?.call() ?? true;
  bool _currentScope(int generation) =>
      mounted && generation == _scopeGeneration && _scopeActive;
  bool _currentRead(int scope, int read) =>
      _currentScope(scope) && _foreground && read == _readGeneration;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    _foreground =
        binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed;
    if (_foreground) _resume();
  }

  @override
  void didUpdateWidget(covariant ShipmentConversationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.embedded != widget.embedded) updateKeepAlive();
    if (oldWidget.orderId != widget.orderId ||
        oldWidget.shipmentId != widget.shipmentId ||
        !identical(oldWidget.scope, widget.scope)) {
      _resetScope();
      unawaited(_refresh());
    } else if (oldWidget.refreshRevision != widget.refreshRevision) {
      unawaited(_refresh());
    }
  }

  void _resetScope() {
    _scopeGeneration++;
    _readGeneration++;
    _conversation = null;
    _conversationId = null;
    _loading = false;
    _sending = false;
    _refreshAfterSend = false;
    _loadFailed = false;
    _clearDraft();
  }

  void _clearDraft() {
    _message.clear();
    _keys.clear();
    _sendUnconfirmed = false;
    _draftTooLong = false;
  }

  bool _exceedsMessageLimit(String body) =>
      utf8.encode(body.trim()).length > _messageByteLimit;

  void _resume() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) {
      unawaited(_refresh());
    });
    unawaited(_refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (foreground) {
      _resume();
    } else {
      _poll?.cancel();
      // Pausing invalidates reads and hides history. An acknowledgement can
      // still settle the exact draft while this shipment remains in scope.
      _readGeneration++;
      setState(() {
        _conversation = null;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _scopeGeneration++;
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _message.dispose();
    _keys.clear();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted || !_foreground) return;
    if (!_scopeActive) {
      setState(_resetScope);
      return;
    }
    if (_sending) {
      _refreshAfterSend = true;
      return;
    }
    if (_loading) return;
    final scope = _scopeGeneration, read = ++_readGeneration;
    setState(() {
      _loading = true;
      _refreshAfterSend = false;
      _loadFailed = false;
    });
    try {
      final value = await widget.load();
      if (!_currentRead(scope, read)) return;
      if (value.orderId != widget.orderId ||
          value.shipmentId != widget.shipmentId) {
        throw const FormatException('Shipment chat reference changed.');
      }
      setState(() {
        if (_conversationId != null && _conversationId != value.id) {
          _clearDraft();
        }
        _conversationId = value.id;
        _conversation = value;
      });
    } catch (_) {
      if (_currentRead(scope, read)) {
        setState(() {
          _conversation = null;
          _loadFailed = true;
        });
      }
    } finally {
      if (_currentRead(scope, read)) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final conversation = _conversation, body = _message.text.trim();
    if (!_foreground ||
        !_scopeActive ||
        _loading ||
        _sending ||
        conversation == null ||
        !conversation.availableAt(DateTime.now()) ||
        body.isEmpty ||
        _exceedsMessageLimit(body)) {
      return;
    }
    final signature = (conversation.id, body);
    final key = _keys.putIfAbsent(signature, IdempotencyKey.generate);
    final scope = _scopeGeneration;
    setState(() {
      _sending = true;
      _sendUnconfirmed = false;
    });
    try {
      final message = await widget.send(conversation.id, body, key);
      if (!_currentScope(scope)) return;
      _keys.remove(signature);
      if (_message.text.trim() == body) _message.clear();
      if (_foreground && _conversation?.id == conversation.id) {
        setState(
          () => _conversation = OrderConversation(
            id: conversation.id,
            orderId: conversation.orderId,
            shipmentId: conversation.shipmentId,
            expiresAt: conversation.expiresAt,
            blocked: conversation.blocked,
            messages: [
              ...conversation.messages.where((item) => item.id != message.id),
              message,
            ],
          ),
        );
      }
    } catch (_) {
      if (_currentScope(scope)) setState(() => _sendUnconfirmed = true);
    } finally {
      if (_currentScope(scope)) {
        setState(() => _sending = false);
        if (_foreground && _refreshAfterSend) unawaited(_refresh());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final copy = Planext4uLocalizations.of(context).shipmentChat;
    final visible = _foreground && _scopeActive;
    final conversation = visible ? _conversation : null;
    final available = conversation?.availableAt(DateTime.now()) ?? false;
    final canCompose = available && !_sending;
    final history = [
      if (visible && _loading) const LinearProgressIndicator(),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x2),
        child: Text(
          copy(
            available ? ShipmentChatText.privacy : ShipmentChatText.unavailable,
          ),
        ),
      ),
      if (visible && (_loadFailed || _sendUnconfirmed))
        Semantics(
          liveRegion: true,
          child: Text(
            copy(
              _loadFailed
                  ? ShipmentChatText.loadFailed
                  : ShipmentChatText.unconfirmed,
            ),
          ),
        ),
      for (final message
          in conversation?.messages ?? const <ChatMessageRecord>[])
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(message.body),
          subtitle: Text(formatIndiaInstant(context, message.createdAt)),
        ),
    ];
    final composer = <Widget>[
      if (visible && conversation != null) ...[
        TextField(
          key: widget.messageFieldKey,
          controller: _message,
          enabled: canCompose,
          maxLength: 2000,
          onChanged: (value) {
            final tooLong = _exceedsMessageLimit(value);
            if (_draftTooLong != tooLong) {
              setState(() => _draftTooLong = tooLong);
            }
          },
          decoration: InputDecoration(
            labelText: copy(ShipmentChatText.message),
            counterText: '',
            errorText: _draftTooLong
                ? copy(ShipmentChatText.messageTooLong)
                : null,
          ),
        ),
        FilledButton(
          onPressed: canCompose && !_loading && !_draftTooLong ? _send : null,
          child: Text(
            copy(_sending ? ShipmentChatText.sending : ShipmentChatText.send),
          ),
        ),
      ],
    ];
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            copy(ShipmentChatText.entry),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          ...history,
          ...composer,
        ],
      );
    }
    const padding = EdgeInsets.all(Planext4uSpacing.x3);
    return Scaffold(
      appBar: AppBar(
        title: Text(copy(ShipmentChatText.title)),
        actions: [
          IconButton(
            tooltip: copy(ShipmentChatText.refresh),
            onPressed: visible && !_loading && !_sending ? _refresh : null,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Planext4uReadingPane(
        maxWidth: 760,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxHeight < 280) {
                return SingleChildScrollView(
                  key: const ValueKey('shipment-chat-scroll'),
                  padding: padding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [...history, ...composer],
                  ),
                );
              }
              return Column(
                children: [
                  Expanded(
                    child: ListView(padding: padding, children: history),
                  ),
                  if (composer.isNotEmpty)
                    Padding(
                      padding: padding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: composer,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
