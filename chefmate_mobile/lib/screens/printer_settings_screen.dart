import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/toast.dart';

// Keys stored in SharedPreferences — printer hardware
const kPrefPrinterType       = 'printer_type';         // 'wifi' | 'usb' | 'dummy'
const kPrefPrinterIp         = 'printer_ip';
const kPrefPrinterPort       = 'printer_port';         // default '9100'
const kPrefPrinterPaperWidth = 'printer_paper_width';  // '58' | '80'
const kPrefPrinterEncoding   = 'printer_encoding';     // 'utf8' | 'cp874'

// Dual printer IPs
const kPrefCashierPrinterIp  = 'cashier_printer_ip';   // Cashier/Billing printer
const kPrefKitchenPrinterIp  = 'kitchen_printer_ip';   // Kitchen KOT printer
const kPrefPrinterPort2      = 'printer_port_2';       // Port for kitchen printer (default '9100')

// Keys stored in SharedPreferences — company / receipt info
const kPrefShopAddress       = 'shop_address';
const kPrefShopPhone         = 'shop_phone';
const kPrefShopTaxId         = 'shop_tax_id';

// ChefMate POS Professional Theme
const _kBg     = Color(0xFFFFFFFF);   // Warm light background
const _kCard   = Color(0xFFFFFFFF);   // White cards
const _kBorder = Color(0xFFE5E7EB);   // Gold border
const _kAccent = Color(0xFFD97706);   // Primary orange
const _kText   = Color(0xFF1F2937);   // Dark text
const _kSub    = Color(0xFF4B5563);   // Medium gray

class PrinterSettingsScreen extends StatefulWidget {
  final bool showBackButton;
  const PrinterSettingsScreen({this.showBackButton = true, super.key});
  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  String _printerType   = 'wifi';
  String _paperWidth    = '80';
  String _encoding      = 'utf8';
  String _shopName      = '';

  final _ipCtrl         = TextEditingController(text: '192.168.1.216');
  final _portCtrl       = TextEditingController(text: '9100');

  // Dual printer IPs
  final _cashierIpCtrl  = TextEditingController(text: '192.168.1.216');
  final _kitchenIpCtrl  = TextEditingController(text: '192.168.1.217');
  final _kitchenPortCtrl = TextEditingController(text: '9100');

  String _statusMsg   = '';
  bool   _statusOk    = false;
  bool   _connecting  = false;
  bool   _saving      = false;

  // Dual printer test status
  String _cashierStatusMsg = '';
  bool   _cashierStatusOk  = false;
  bool   _cashierConnecting = false;

  String _kitchenStatusMsg = '';
  bool   _kitchenStatusOk  = false;
  bool   _kitchenConnecting = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _cashierIpCtrl.dispose();
    _kitchenIpCtrl.dispose();
    _kitchenPortCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _printerType        = prefs.getString(kPrefPrinterType)       ?? 'wifi';
      _paperWidth         = prefs.getString(kPrefPrinterPaperWidth) ?? '80';
      _encoding           = prefs.getString(kPrefPrinterEncoding)   ?? 'utf8';
      _ipCtrl.text        = prefs.getString(kPrefPrinterIp)         ?? '192.168.1.216';
      _portCtrl.text      = prefs.getString(kPrefPrinterPort)       ?? '9100';
      _cashierIpCtrl.text = prefs.getString(kPrefCashierPrinterIp)  ?? '192.168.1.216';
      _kitchenIpCtrl.text = prefs.getString(kPrefKitchenPrinterIp)  ?? '192.168.1.217';
      _kitchenPortCtrl.text = prefs.getString(kPrefPrinterPort2)    ?? '9100';
      _shopName           = prefs.getString('shop_name')             ?? '';
    });
  }

  Future<void> _saveSettings() async {
    final ip   = _ipCtrl.text.trim();
    final port = _portCtrl.text.trim();
    final cashierIp = _cashierIpCtrl.text.trim();
    final kitchenIp = _kitchenIpCtrl.text.trim();
    final kitchenPort = _kitchenPortCtrl.text.trim();

    // Validate cashier and kitchen printer IPs
    if (cashierIp.isEmpty && kitchenIp.isEmpty && _printerType == 'wifi') {
      _showSnack('Please enter at least one printer IP address (Cashier or Kitchen)', false);
      return;
    }
    if (cashierIp.isNotEmpty && int.tryParse(kitchenPort) == null) {
      _showSnack('Invalid kitchen printer port number', false);
      return;
    }

    if (_printerType == 'wifi') {
      if (ip.isEmpty) {
        _showSnack('Please enter a printer IP address', false);
        return;
      }
      if (int.tryParse(port) == null) {
        _showSnack('Invalid port number', false);
        return;
      }
    }
    if (_printerType == 'usb') {
      // USB/Built-in defaults to 127.0.0.1:9100 — set automatically
      _ipCtrl.text   = '127.0.0.1';
      _portCtrl.text = '9100';
    }

    setState(() => _saving = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kPrefPrinterType,       _printerType);
    await prefs.setString(kPrefPrinterPaperWidth, _paperWidth);
    await prefs.setString(kPrefPrinterEncoding,   _encoding);
    await prefs.setString(kPrefPrinterIp,         ip);
    await prefs.setString(kPrefPrinterPort,        port.isEmpty ? '9100' : port);

    // Save dual printer IPs
    await prefs.setString(kPrefCashierPrinterIp,  cashierIp);
    await prefs.setString(kPrefKitchenPrinterIp,  kitchenIp);
    await prefs.setString(kPrefPrinterPort2,      kitchenPort.isEmpty ? '9100' : kitchenPort);

    setState(() => _saving = false);
    _showSnack('Settings saved', true);
  }

  Future<void> _testConnect() async {
    final ip   = _ipCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 9100;

    if (ip.isEmpty) {
      _showSnack('Enter an IP address first', false);
      return;
    }
    setState(() { _connecting = true; _statusMsg = 'Connecting...'; _statusOk = false; });

    try {
      final socket = await Socket.connect(ip, port,
          timeout: const Duration(seconds: 5));
      await socket.close();
      setState(() {
        _statusMsg = 'Connected successfully';
        _statusOk  = true;
      });
    } catch (e) {
      setState(() {
        _statusMsg = 'Could not connect to Wi-Fi printer';
        _statusOk  = false;
      });
    } finally {
      setState(() => _connecting = false);
    }
  }

  Future<void> _testPrint() async {
    final ip   = _ipCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 9100;

    if (ip.isEmpty) {
      _showSnack('Enter an IP address first', false);
      return;
    }
    setState(() { _connecting = true; _statusMsg = 'Sending test print...'; _statusOk = false; });

    try {
      final socket = await Socket.connect(ip, port,
          timeout: const Duration(seconds: 5));
      socket.add(_buildTestBytes());
      await socket.flush();
      await socket.close();
      setState(() { _statusMsg = 'Test print sent successfully'; _statusOk = true; });
    } catch (e) {
      setState(() { _statusMsg = 'Print failed: could not connect'; _statusOk = false; });
    } finally {
      setState(() => _connecting = false);
    }
  }

  Future<void> _demoVoucher() async {
    final ip   = _ipCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 9100;

    if (ip.isEmpty) {
      _showSnack('Enter an IP address first', false);
      return;
    }
    setState(() { _connecting = true; _statusMsg = 'Printing demo voucher...'; _statusOk = false; });

    try {
      final socket = await Socket.connect(ip, port,
          timeout: const Duration(seconds: 5));
      socket.add(_buildDemoVoucherBytes());
      await socket.flush();
      await socket.close();
      setState(() { _statusMsg = 'Demo voucher printed'; _statusOk = true; });
    } catch (e) {
      setState(() { _statusMsg = 'Print failed: could not connect'; _statusOk = false; });
    } finally {
      setState(() => _connecting = false);
    }
  }

  // ── Cashier Printer Test Methods ───────────────────────────────────────

  Future<void> _testCashierConnect() async {
    final ip = _cashierIpCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 9100;

    if (ip.isEmpty) {
      _showSnack('Enter cashier printer IP first', false);
      return;
    }
    setState(() { _cashierConnecting = true; _cashierStatusMsg = 'Connecting...'; _cashierStatusOk = false; });

    try {
      final socket = await Socket.connect(ip, port,
          timeout: const Duration(seconds: 5));
      await socket.close();
      setState(() {
        _cashierStatusMsg = 'Connected successfully';
        _cashierStatusOk  = true;
      });
    } catch (e) {
      setState(() {
        _cashierStatusMsg = 'Could not connect to cashier printer';
        _cashierStatusOk  = false;
      });
    } finally {
      setState(() => _cashierConnecting = false);
    }
  }

  Future<void> _testCashierPrint() async {
    final ip = _cashierIpCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 9100;

    if (ip.isEmpty) {
      _showSnack('Enter cashier printer IP first', false);
      return;
    }
    setState(() { _cashierConnecting = true; _cashierStatusMsg = 'Sending test print...'; _cashierStatusOk = false; });

    try {
      final socket = await Socket.connect(ip, port,
          timeout: const Duration(seconds: 5));
      socket.add(_buildTestBytes());
      await socket.flush();
      await socket.close();
      setState(() { _cashierStatusMsg = 'Test print sent successfully'; _cashierStatusOk = true; });
    } catch (e) {
      setState(() { _cashierStatusMsg = 'Print failed: could not connect'; _cashierStatusOk = false; });
    } finally {
      setState(() => _cashierConnecting = false);
    }
  }

  // ── Kitchen Printer Test Methods ───────────────────────────────────────

  Future<void> _testKitchenConnect() async {
    final ip = _kitchenIpCtrl.text.trim();
    final port = int.tryParse(_kitchenPortCtrl.text.trim()) ?? 9100;

    if (ip.isEmpty) {
      _showSnack('Enter kitchen printer IP first', false);
      return;
    }
    setState(() { _kitchenConnecting = true; _kitchenStatusMsg = 'Connecting...'; _kitchenStatusOk = false; });

    try {
      final socket = await Socket.connect(ip, port,
          timeout: const Duration(seconds: 5));
      await socket.close();
      setState(() {
        _kitchenStatusMsg = 'Connected successfully';
        _kitchenStatusOk  = true;
      });
    } catch (e) {
      setState(() {
        _kitchenStatusMsg = 'Could not connect to kitchen printer';
        _kitchenStatusOk  = false;
      });
    } finally {
      setState(() => _kitchenConnecting = false);
    }
  }

  Future<void> _testKitchenPrint() async {
    final ip = _kitchenIpCtrl.text.trim();
    final port = int.tryParse(_kitchenPortCtrl.text.trim()) ?? 9100;

    if (ip.isEmpty) {
      _showSnack('Enter kitchen printer IP first', false);
      return;
    }
    setState(() { _kitchenConnecting = true; _kitchenStatusMsg = 'Sending KOT test print...'; _kitchenStatusOk = false; });

    try {
      final socket = await Socket.connect(ip, port,
          timeout: const Duration(seconds: 5));
      socket.add(_buildKotTestBytes());
      await socket.flush();
      await socket.close();
      setState(() { _kitchenStatusMsg = 'KOT test print sent successfully'; _kitchenStatusOk = true; });
    } catch (e) {
      setState(() { _kitchenStatusMsg = 'Print failed: could not connect'; _kitchenStatusOk = false; });
    } finally {
      setState(() => _kitchenConnecting = false);
    }
  }

  void _showSnack(String msg, bool ok) {
    if (!mounted) return;
    showTopToast(context, msg, error: !ok);
  }

  // ── ESC/POS helper bytes ──────────────────────────────────────────────

  int get _lineWidth => _paperWidth == '58' ? 32 : 48;
  String get _divider => '-' * _lineWidth;

  List<int> _esc(String s) {
    final bytes = <int>[];
    for (final c in s.runes) {
      bytes.add(c & 0xFF);
    }
    bytes.add(0x0A); // newline
    return bytes;
  }

  List<int> _buildTestBytes() => [
    0x1B, 0x40,           // ESC @ — init
    0x1B, 0x61, 0x01,     // center
    0x1B, 0x45, 0x01,     // bold on
    ..._esc('NightPulse POS'),
    0x1B, 0x45, 0x00,     // bold off
    ..._esc('Test Print'),
    ..._esc(_divider),
    0x1B, 0x61, 0x00,     // left
    ..._esc('Printer: Wi-Fi ESC/POS'),
    ..._esc('IP   : ${_ipCtrl.text.trim()}'),
    ..._esc('Port : ${_portCtrl.text.trim()}'),
    ..._esc('Paper: ${_paperWidth}mm'),
    ..._esc(_divider),
    0x1B, 0x61, 0x01,
    ..._esc('Printer OK!'),
    ..._esc(''), ..._esc(''), ..._esc(''),
    0x1D, 0x56, 0x42, 0x05, // cut
  ];

  List<int> _buildDemoVoucherBytes() {
    final now  = DateTime.now();
    final date = '${now.day.toString().padLeft(2,'0')}/${now.month.toString().padLeft(2,'0')}/${now.year}';
    final time = '${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}';
    final w    = _lineWidth;

    String lr(String l, String r) {
      final sp = w - l.length - r.length;
      return sp > 0 ? '$l${' ' * sp}$r' : '$l $r';
    }

    return [
      0x1B, 0x40,
      0x1B, 0x61, 0x01,
      0x1B, 0x45, 0x01, 0x1B, 0x21, 0x30,
      ..._esc('NightPulse'),
      0x1B, 0x21, 0x00, 0x1B, 0x45, 0x00,
      ..._esc('DEMO VOUCHER'),
      ..._esc(_divider),
      0x1B, 0x61, 0x00,
      ..._esc('Table : T-01'),
      ..._esc('No    : DEMO-001'),
      ..._esc('Date  : $date  $time'),
      ..._esc(_divider),
      0x1B, 0x45, 0x01,
      ..._esc(lr('ITEM', 'TOTAL')),
      0x1B, 0x45, 0x00,
      ..._esc(_divider),
      ..._esc(lr('Beer Chang x2', '฿220.00')),
      ..._esc(lr('Pad Thai x1',   '฿120.00')),
      ..._esc(lr('Tom Yum x1',    '฿150.00')),
      ..._esc(_divider),
      ..._esc(lr('Subtotal:', '฿490.00')),
      ..._esc(lr('Discount:', '-฿0.00')),
      ..._esc('=' * w),
      0x1B, 0x61, 0x01,
      0x1B, 0x45, 0x01, 0x1B, 0x21, 0x30,
      ..._esc('฿ 490.00'),
      0x1B, 0x21, 0x00, 0x1B, 0x45, 0x00,
      ..._esc('=' * w),
      0x1B, 0x61, 0x00,
      ..._esc(lr('Payment:', 'Cash')),
      ..._esc(_divider),
      0x1B, 0x61, 0x01,
      ..._esc('Thank you for your visit!'),
      ..._esc(''), ..._esc(''), ..._esc(''),
      0x1D, 0x56, 0x42, 0x05,
    ];
  }

  List<int> _buildKotTestBytes() {
    final now  = DateTime.now();
    final date = '${now.day.toString().padLeft(2,'0')}/${now.month.toString().padLeft(2,'0')}/${now.year}';
    final time = '${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}';
    final w    = 48;

    String lr(String l, String r) {
      final sp = w - l.length - r.length;
      return sp > 0 ? '$l${' ' * sp}$r' : '$l $r';
    }

    return [
      0x1B, 0x40,
      0x1B, 0x61, 0x01,
      0x1B, 0x45, 0x01,
      ..._esc('NightPulse'),
      0x1B, 0x45, 0x00,
      ..._esc('*** KOT TEST ***'),
      ..._esc('-' * w),
      0x1B, 0x61, 0x00,
      ..._esc('Order : #TEST-001'),
      ..._esc('Table : KITCHEN-TEST'),
      ..._esc('Date  : $date  $time'),
      ..._esc('-' * w),
      0x1B, 0x45, 0x01,
      ..._esc(lr('ITEM', 'QTY')),
      0x1B, 0x45, 0x00,
      ..._esc('-' * w),
      ..._esc(lr('Pad Thai', '2')),
      ..._esc(lr('Green Curry', '1')),
      ..._esc(lr('Fried Rice', '1')),
      ..._esc('-' * w),
      0x1B, 0x61, 0x01,
      ..._esc('Kitchen Printer OK!'),
      ..._esc(''), ..._esc(''),
      0x1D, 0x56, 0x42, 0x05,
    ];
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: widget.showBackButton
            ? TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back', style: TextStyle(color: Color(0xFF52C41A), fontSize: 15)),
              )
            : null,
        leadingWidth: 70,
        title: const Text('Printer Settings',
            style: TextStyle(color: _kText, fontWeight: FontWeight.bold, fontSize: 20)),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          _companyInfoCard(),
          const SizedBox(height: 12),
          _permissionsCard(),
          const SizedBox(height: 12),
          _printerTypeCard(),
          const SizedBox(height: 12),
          _receiptFormatCard(),
          const SizedBox(height: 12),
          if (_printerType == 'wifi') ...[
            _wifiConfigCard(),
            const SizedBox(height: 12),
            _dualPrinterIpCard(),
            const SizedBox(height: 12),

            // Main printer status and buttons
            _statusCard(),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _actionButton('Connect', _connecting ? null : _testConnect, outline: false)),
              const SizedBox(width: 10),
              Expanded(child: _actionButton('Test Print', _connecting ? null : _testPrint, outline: false)),
            ]),
            const SizedBox(height: 10),
            _actionButton('Print Demo Voucher', _connecting ? null : _demoVoucher, outline: false),
            const SizedBox(height: 16),

            // Cashier printer test section
            _buildDualPrinterTestSection(
              title: 'Cashier Printer Test',
              statusMsg: _cashierStatusMsg,
              statusOk: _cashierStatusOk,
              isConnecting: _cashierConnecting,
              onConnect: _testCashierConnect,
              onPrint: _testCashierPrint,
            ),
            const SizedBox(height: 16),

            // Kitchen printer test section
            _buildDualPrinterTestSection(
              title: 'Kitchen Printer Test',
              statusMsg: _kitchenStatusMsg,
              statusOk: _kitchenStatusOk,
              isConnecting: _kitchenConnecting,
              onConnect: _testKitchenConnect,
              onPrint: _testKitchenPrint,
              isKitchen: true,
            ),
            const SizedBox(height: 10),
          ],
          if (_printerType == 'usb') ...[
            _usbInfoCard(),
            const SizedBox(height: 12),
            _statusCard(),
            const SizedBox(height: 16),
            _actionButton('Test Connection', _connecting ? null : _testConnect, outline: false),
            const SizedBox(height: 10),
            _actionButton('Test Print', _connecting ? null : _testPrint, outline: false),
            const SizedBox(height: 10),
            _actionButton('Print Demo Voucher', _connecting ? null : _demoVoucher, outline: false),
            const SizedBox(height: 10),
          ],
          _actionButton(
            _saving ? 'Saving...' : 'Save Settings',
            _saving ? null : _saveSettings,
            color: _kAccent,
            outline: false,
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _companyInfoCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.store_rounded, color: _kAccent, size: 18),
          SizedBox(width: 8),
          Text('Company / Receipt Info', style: TextStyle(color: _kText, fontSize: 15, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 4),
        Text('Printed at top of every invoice and bill summary.',
            style: TextStyle(color: _kSub, fontSize: 12)),
        const SizedBox(height: 12),
        if (_shopName.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _kAccent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _kAccent.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              const Icon(Icons.business_rounded, color: _kAccent, size: 15),
              const SizedBox(width: 8),
              Expanded(child: Text(_shopName,
                  style: const TextStyle(color: _kAccent, fontSize: 14, fontWeight: FontWeight.w700))),
              Text('from login', style: TextStyle(color: _kSub, fontSize: 11)),
            ]),
          ),
          const SizedBox(height: 10),
        ],
      ]),
    );
  }

  Widget _permissionsCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Permissions', style: TextStyle(color: _kText, fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(
          'Bluetooth permissions are requested only when needed. '
          'Wi-Fi uses network access from the manifest. '
          'USB permission is requested per connected device.',
          style: TextStyle(color: _kSub, fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _outlineButton('Grant Bluetooth', null, const Color(0xFF52C41A))),
          const SizedBox(width: 10),
          Expanded(child: _outlineButton('Refresh Devices', null, _kSub)),
        ]),
      ]),
    );
  }

  Widget _printerTypeCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Printer type', style: TextStyle(color: _kText, fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        RadioGroup<String>(
          groupValue: _printerType,
          onChanged: (v) => setState(() => _printerType = v!),
          child: Column(children: [
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dummy', style: TextStyle(color: _kText, fontSize: 14)),
              subtitle: const Text('No printing — silently skip', style: TextStyle(color: _kSub, fontSize: 12)),
              value: 'dummy',
              activeColor: const Color(0xFF52C41A),
            ),
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              title: const Text('Wi-Fi / LAN ESC/POS', style: TextStyle(color: _kText, fontSize: 14)),
              subtitle: const Text('Network thermal printer via TCP/IP (port 9100)', style: TextStyle(color: _kSub, fontSize: 12)),
              value: 'wifi',
              activeColor: const Color(0xFF52C41A),
            ),
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              title: const Text('USB / Built-in Printer', style: TextStyle(color: _kText, fontSize: 14)),
              subtitle: const Text('Device built-in or USB thermal printer (localhost:9100)', style: TextStyle(color: _kSub, fontSize: 12)),
              value: 'usb',
              activeColor: const Color(0xFF52C41A),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _receiptFormatCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Receipt format', style: TextStyle(color: _kText, fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        const Text('Encoding', style: TextStyle(color: _kSub, fontSize: 13)),
        const SizedBox(height: 4),
        RadioGroup<String>(
          groupValue: _encoding,
          onChanged: (v) => setState(() => _encoding = v!),
          child: Column(children: [
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero, dense: true,
              title: const Text('UTF-8 (default)', style: TextStyle(color: _kText, fontSize: 13)),
              value: 'utf8', activeColor: const Color(0xFF52C41A),
            ),
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero, dense: true,
              title: const Text('Thai Windows-874', style: TextStyle(color: _kText, fontSize: 13)),
              value: 'cp874', activeColor: const Color(0xFF52C41A),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        const Text('Paper width', style: TextStyle(color: _kSub, fontSize: 13)),
        const SizedBox(height: 4),
        RadioGroup<String>(
          groupValue: _paperWidth,
          onChanged: (v) => setState(() => _paperWidth = v!),
          child: Column(children: [
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero, dense: true,
              title: const Text('58 mm (32 chars)', style: TextStyle(color: _kText, fontSize: 13)),
              value: '58', activeColor: const Color(0xFF52C41A),
            ),
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero, dense: true,
              title: const Text('80 mm (48 chars)', style: TextStyle(color: _kText, fontSize: 13)),
              value: '80', activeColor: const Color(0xFF52C41A),
            ),
          ]),
        ),
        const SizedBox(height: 6),
        Text(
          'Use CP874 for most Thai thermal printers. Use 80 mm width for wider rolls.',
          style: TextStyle(color: _kSub.withValues(alpha: 0.7), fontSize: 12),
        ),
      ]),
    );
  }

  Widget _wifiConfigCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Wi-Fi / LAN ESC/POS', style: TextStyle(color: _kText, fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        _inputField('Printer IP address', _ipCtrl, const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 10),
        _inputField('Port (default 9100)', _portCtrl, TextInputType.number),
      ]),
    );
  }

  Widget _dualPrinterIpCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.print_rounded, color: _kAccent, size: 18),
          SizedBox(width: 8),
          Text('Dual Printer Configuration', style: TextStyle(color: _kText, fontSize: 15, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 4),
        Text('Configure separate printer IPs for Cashier and Kitchen KOT printing.',
            style: TextStyle(color: _kSub, fontSize: 12)),
        const SizedBox(height: 12),

        // Cashier Printer
        const Text('Cashier Printer (Billing)', style: TextStyle(color: _kAccent, fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        _inputField('Cashier Printer IP', _cashierIpCtrl, const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 12),

        // Kitchen Printer
        const Text('Kitchen Printer (KOT)', style: TextStyle(color: _kAccent, fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        _inputField('Kitchen Printer IP', _kitchenIpCtrl, const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 10),
        _inputField('Kitchen Printer Port (default 9100)', _kitchenPortCtrl, TextInputType.number),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _kAccent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _kAccent.withValues(alpha: 0.3)),
          ),
          child: const Row(children: [
            Icon(Icons.info_outline_rounded, color: _kAccent, size: 14),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'KOT will print to Kitchen IP only. Leave empty to disable.',
                style: TextStyle(color: _kAccent, fontSize: 12),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _usbInfoCard() {
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.usb_rounded, color: Color(0xFF13C2C2), size: 18),
          SizedBox(width: 8),
          Text('USB / Built-in Printer', style: TextStyle(color: _kText, fontSize: 15, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF13C2C2).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF13C2C2).withValues(alpha: 0.3)),
          ),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Connects to localhost:9100',
                style: TextStyle(color: Color(0xFF13C2C2), fontSize: 13, fontWeight: FontWeight.w700)),
            SizedBox(height: 6),
            Text(
              'Works with Android POS devices that expose a built-in '
              'thermal printer on a local TCP socket (e.g. SUNMI, XPRINTER, '
              'iMin). If your device uses a different port, save the settings '
              'after switching to USB type — it will be set automatically.',
              style: TextStyle(color: Color(0xFF8A8A9A), fontSize: 12, height: 1.5),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Icons.info_outline_rounded, color: Color(0xFF8A8A9A), size: 14),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Paper width and encoding settings below still apply.',
              style: TextStyle(color: _kSub.withValues(alpha: 0.7), fontSize: 12),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _statusCard() {
    final hasMsg = _statusMsg.isNotEmpty;
    final txt = hasMsg
        ? (_connecting ? 'Status: CONNECTING...' : (_statusOk ? 'Status: CONNECTED' : 'Status: DISCONNECTED'))
        : 'Status: NOT TESTED';
    return _card(
      color: hasMsg && !_connecting
          ? (_statusOk ? const Color(0xFF1A2E1A) : const Color(0xFF2E1A1A))
          : _kCard,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(
            _connecting ? Icons.hourglass_top : (_statusOk && hasMsg ? Icons.check_circle : Icons.cancel),
            color: _connecting ? Colors.orange : (_statusOk && hasMsg ? const Color(0xFF52C41A) : const Color(0xFFFF4D4F)),
            size: 18,
          ),
          const SizedBox(width: 8),
          Text(txt, style: TextStyle(
            color: _connecting ? Colors.orange : (_statusOk && hasMsg ? const Color(0xFF52C41A) : const Color(0xFFFF4D4F)),
            fontWeight: FontWeight.w700,
            fontSize: 14,
          )),
        ]),
        if (hasMsg && !_connecting) ...[
          const SizedBox(height: 4),
          Text(_statusMsg, style: const TextStyle(color: _kSub, fontSize: 13)),
        ],
      ]),
    );
  }

  Widget _buildDualPrinterTestSection({
    required String title,
    required String statusMsg,
    required bool statusOk,
    required bool isConnecting,
    required VoidCallback onConnect,
    required VoidCallback onPrint,
    bool isKitchen = false,
  }) {
    final hasMsg = statusMsg.isNotEmpty;
    final statusTxt = hasMsg
        ? (isConnecting ? 'Status: CONNECTING...' : (statusOk ? 'Status: CONNECTED' : 'Status: DISCONNECTED'))
        : 'Status: NOT TESTED';

    return Column(children: [
      _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(
              isKitchen ? Icons.restaurant_rounded : Icons.print_rounded,
              color: _kAccent,
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(color: _kText, fontSize: 15, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: hasMsg && !isConnecting
                  ? (statusOk ? const Color(0xFF1A2E1A) : const Color(0xFF2E1A1A))
                  : _kBorder,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: hasMsg && !isConnecting
                    ? (statusOk ? const Color(0xFF52C41A).withValues(alpha: 0.3) : const Color(0xFFFF4D4F).withValues(alpha: 0.3))
                    : _kBorder,
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(
                  isConnecting ? Icons.hourglass_top : (statusOk && hasMsg ? Icons.check_circle : Icons.cancel),
                  color: isConnecting ? Colors.orange : (statusOk && hasMsg ? const Color(0xFF52C41A) : const Color(0xFFFF4D4F)),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(statusTxt, style: TextStyle(
                  color: isConnecting ? Colors.orange : (statusOk && hasMsg ? const Color(0xFF52C41A) : const Color(0xFFFF4D4F)),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                )),
              ]),
              if (hasMsg && !isConnecting) ...[
                const SizedBox(height: 6),
                Text(statusMsg, style: const TextStyle(color: _kSub, fontSize: 12)),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _actionButton('Connect', isConnecting ? null : onConnect, outline: true, color: _kAccent)),
            const SizedBox(width: 10),
            Expanded(
              child: _actionButton(
                isKitchen ? 'Print KOT' : 'Test Print',
                isConnecting ? null : onPrint,
                outline: false,
                color: isKitchen ? const Color(0xFF13C2C2) : const Color(0xFF52C41A),
              ),
            ),
          ]),
        ]),
      ),
    ]);
  }

  // ── Reusable widgets ──────────────────────────────────────────────────

  Widget _card({required Widget child, Color color = _kCard}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: child,
    );
  }

  Widget _inputField(String label, TextEditingController ctrl, TextInputType keyboard) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboard,
      style: const TextStyle(color: _kText, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _kSub, fontSize: 13),
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: _kBorder),
          borderRadius: BorderRadius.circular(8),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Color(0xFF52C41A)),
          borderRadius: BorderRadius.circular(8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }

  Widget _actionButton(String label, VoidCallback? onTap, {bool outline = false, Color color = const Color(0xFF52C41A)}) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: outline
          ? OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: color.withValues(alpha: 0.6)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            )
          : ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: color.withValues(alpha: 0.85),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                elevation: 0,
              ),
              child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
    );
  }

  Widget _outlineButton(String label, VoidCallback? onTap, Color color) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: color),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.symmetric(vertical: 10),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 13)),
    );
  }
}
