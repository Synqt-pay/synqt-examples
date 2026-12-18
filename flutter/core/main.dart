// Core edition: the SYNQT API client only (synqt_core). It has no payment sheet and no Payment Web App, so synqt_ui is
// not in this build. It pays with one fixed method and dummy payer details. Run with: flutter run -t core/main.dart
// (pubspec step in README, Editions).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:synqt_core/synqt_core.dart'; // the whole SDK in this edition

const returnUrl = 'https://example.com/synqt/return';
const callbackUrl = 'https://example.com/synqt/callback'; // nothing listens; fine for testing

void main() => runApp(const MaterialApp(title: 'Synqt Demo (core)', home: CorePage()));

/// Core-only test screen. Fields are filled by scripts/sandbox-token.sh (Paste from script), or by hand.
class CorePage extends StatefulWidget {
  const CorePage({super.key});

  @override
  State<CorePage> createState() => _CorePageState();
}

class _CorePageState extends State<CorePage> {
  var _environment = SynqtEnvironment.sandbox;
  final _fields = {
    for (final key in ['merchantCode', 'idPayin', 'token', 'amount', 'currencyCode', 'secret'])
      key: TextEditingController(),
  };
  var _output = '';
  var _pill = ('No payin', Colors.grey);
  Timer? _poll;

  static const _labels = {
    'merchantCode': 'Merchant code',
    'idPayin': 'Payin ID',
    'token': 'Token',
    'amount': 'Amount',
    'currencyCode': 'Currency',
    'secret': 'Merchant secret key (only without a private key)',
  };

  @override
  void initState() {
    super.initState();
    _fields['amount']!.text = '100.00';
    _fields['currencyCode']!.text = 'ZAR';
  }

  @override
  void dispose() {
    _poll?.cancel();
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _value(String key) => _fields[key]!.text.trim();

  /// The order being tested, from the fields on screen.
  Payin _payin() => Synqt(_environment).payin(
    token: _value('token'),
    payinId: _value('idPayin'),
    money: Money(amount: _value('amount'), currencyCode: _value('currencyCode')),
    returnUrl: returnUrl,
    callbackUrl: callbackUrl,
  );

  /// The one method this edition pays with. Dummy payer details only; the payer's own details need the UI edition.
  Future<String> _pay() async {
    final payin = _payin();
    // SYNQT wants a bank for OFFLINE, so the first one it lists is sent.
    final bank = (await payin.availablePaymentOptions())
        .where((option) => option.code == 'OFFLINE')
        .expand((option) => option.operators)
        .firstOrNull;
    if (bank == null) throw StateError('SYNQT lists no bank for OFFLINE on this payin');
    final result = await payin.create(
      OfflineMethod(
        paymentOperatorCode: bank.code,
        emailAddress: 'test@example.com',
        customerName: PersonName(firstName: 'Test', lastName: 'Payer'),
      ),
    );
    _follow(payin);
    final next = switch (result) {
      RedirectResult(:final httpMethod, :final url) => 'Redirect $httpMethod $url',
      InstructionsResult(:final paymentMethod, :final nextStep) =>
        'Method ${paymentMethod.paymentMethodCode}\nReference ${nextStep.reference}\nExpires ${nextStep.expiresAt}',
    };
    return '$next\n\n${await _latestStatus(payin)}';
  }

  /// Keeps the status pill current: every 5 seconds until the status can no longer change.
  void _follow(Payin payin) {
    _poll?.cancel();
    Future<void> check() async {
      try {
        final status = (await payin.status()).status;
        if (!mounted) return;
        setState(
          () => _pill = (
            status.code,
            switch (status) {
              PayinState.success => Colors.green,
              PayinState.failed || PayinState.refused => Colors.red,
              PayinState.processing => Colors.orange,
              PayinState.unknown => Colors.grey,
            },
          ),
        );
        if (status.isFinal) _poll?.cancel();
      } on SynqtApiException catch (error) {
        // SYNQT answers 410 Gone for a payin ID it doesn't have yet.
        if (mounted) {
          setState(() => _pill = (error.httpCode == 410 ? 'Not started' : 'HTTP ${error.httpCode}', Colors.grey));
        }
      } on Exception {
        if (mounted) setState(() => _pill = ('Offline', Colors.grey));
      }
    }

    unawaited(check());
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => unawaited(check()));
  }

  /// For display only: an order is paid when the backend's own status check says so.
  Future<String> _latestStatus(Payin payin) async {
    try {
      final payinStatus = await payin.status();
      final failure = payinStatus.failureReason;
      return 'Status: ${payinStatus.status.code}${failure == null ? '' : '\nFailure: ${failure.code}'}';
    } on SynqtApiException catch (error) {
      return 'Status unavailable: HTTP ${error.httpCode} ${error.errors.map((apiError) => apiError.code).join(', ')}';
    } on Exception {
      return 'Status unavailable: could not reach SYNQT';
    }
  }

  /// Codes only: the names and wording for payers come from the UI edition.
  Future<String> _options() async {
    final options = await _payin().availablePaymentOptions();
    return '${options.length} payment options\n\n${options.map((option) => '${option.code}  ${option.operators.map((op) => op.code).join(', ')}').join('\n')}';
  }

  /// Needs a token with GET /payment-operators: the secret-key button asks for it, a PAYIN_CREATE token does not have it.
  Future<String> _paymentOperators() async {
    try {
      final operators = await Synqt(_environment).paymentOperators(token: _value('token'));
      return '${operators.length} payment operators\n\n${operators.map((op) {
        final providers = op.externalProviders.map((provider) => '${provider.code} (${provider.name})').join(', ');
        return '${op.code}  ${op.name}${providers.isEmpty ? '' : '\n    providers: $providers'}';
      }).join('\n')}';
    } on SynqtApiException catch (error) {
      if (error.httpCode != 403) rethrow;
      return 'HTTP 403: this token cannot list payment operators. Use "Get token with secret key", which asks for GET /payment-operators.';
    }
  }

  /// Same request as the UI edition's secret fallback. Kept out of the SDK on purpose: a merchant secret must never
  /// ship in a real app.
  Future<String> _tokenFromSecret() async {
    // A payin ID is used once, so every token gets a fresh one.
    final id = 'test-${DateTime.now().millisecondsSinceEpoch}';
    _fields['idPayin']!.text = id;
    final money = _payin().money;
    final response = await http.post(
      Uri.parse('${_environment.apiBaseUrl}/auth-tokens'),
      headers: {'Content-Type': 'application/json', 'Accept': 'application/json', 'X-API-Version': '2'},
      body: jsonEncode({
        'merchantCode': _value('merchantCode'),
        'secret': _value('secret'),
        'validitySecs': 1800,
        'operations': [
          'POST /payins/!availablePaymentOptions',
          'POST /payins/$id',
          'GET /payins/$id',
          'GET /merchant-info',
          'GET /payment-operators',
        ],
        'money': money.toJson(),
      }),
    );
    final token = response.statusCode == 200 ? (jsonDecode(response.body) as Map)['token'] as String? : null;
    if (token == null) return 'Token request failed: HTTP ${response.statusCode}\n${response.body}'; // test screen only
    _fields['token']!.text = token;
    return 'Token issued for $id on ${_environment.name}';
  }

  /// scripts/sandbox-token.sh copies its values as JSON; the iOS Simulator shares the Mac's clipboard.
  Future<String> _pasteFromScript() async {
    final data = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    Map<String, Object?>? values;
    try {
      values = jsonDecode(data ?? '') as Map<String, Object?>;
    } on Object {
      return 'The clipboard holds no values from scripts/sandbox-token.sh.';
    }
    setState(() {
      _environment =
          SynqtEnvironment.values.where((environment) => environment.name == values!['environment']).firstOrNull ??
          _environment;
      for (final entry in values!.entries) {
        if (_fields.containsKey(entry.key) && entry.value is String) _fields[entry.key]!.text = entry.value! as String;
      }
    });
    return 'Pasted ${values.keys.toList()..sort()}';
  }

  void _run(Future<String> Function() block) {
    setState(() => _output = '…');
    block().then(
      (message) {
        if (mounted) setState(() => _output = message);
      },
      onError: (Object error) {
        if (mounted) {
          setState(
            () => _output = error is SynqtApiException
                ? 'HTTP ${error.httpCode}\n${error.errors.map((apiError) => '${apiError.code} ${apiError.field ?? ''} ${apiError.description ?? ''}').join('\n')}'
                : '$error',
          );
        }
      },
    );
  }

  Widget _action(String label, Future<String> Function() block) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: OutlinedButton(onPressed: () => _run(block), child: Text(label)),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Synqt Demo (core)'),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Semantics(
            label: 'Payment status: ${_pill.$1}',
            child: Chip(label: Text(_pill.$1), backgroundColor: _pill.$2),
          ),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<SynqtEnvironment>(
          showSelectedIcon: false, // the check mark makes SANDBOX wrap on narrow phones
          segments: [
            for (final environment in SynqtEnvironment.values)
              ButtonSegment(value: environment, label: Text(environment.name.toUpperCase())),
          ],
          selected: {_environment},
          onSelectionChanged: (selection) => setState(() => _environment = selection.first),
        ),
        const SizedBox(height: 8),
        for (final entry in _fields.entries)
          TextField(
            controller: entry.value,
            decoration: InputDecoration(labelText: _labels[entry.key]),
            obscureText: entry.key == 'secret',
            autocorrect: false,
          ),
        const SizedBox(height: 16),
        _action('Paste from script', _pasteFromScript),
        _action('Get token with secret key', _tokenFromSecret),
        _action('Available payment options', _options),
        _action('Payment operators', _paymentOperators),
        _action('Pay with OFFLINE (dummy payer)', _pay),
        _action('Get status', () async => '${await _payin().status()}'),
        SelectableText(_output, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
      ],
    ),
  );
}
