import 'package:flutter/material.dart';
import 'package:temp_wallet/services/content_processor.dart';
import 'package:temp_wallet/services/share_receiver_service.dart';
import 'package:temp_wallet/services/wallet_repository.dart';
import 'package:temp_wallet/state/wallet_controller.dart';
import 'package:temp_wallet/ui/screens/home_screen.dart';
import 'package:temp_wallet/ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TempWalletApp());
}

class TempWalletApp extends StatefulWidget {
  const TempWalletApp({super.key, this.controller, this.shareReceiver});

  final WalletController? controller;
  final ShareReceiverService? shareReceiver;

  @override
  State<TempWalletApp> createState() => _TempWalletAppState();
}

class _TempWalletAppState extends State<TempWalletApp> {
  late final WalletRepository _repository;
  late final WalletController _controller;
  late final ShareReceiverService _shareReceiver;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _repository = WalletRepository();
    _controller =
        widget.controller ??
        WalletController(
          repository: _repository,
          processor: ContentProcessor(_repository),
        );
    _shareReceiver = widget.shareReceiver ?? ShareReceiverService();
  }

  @override
  void dispose() {
    _shareReceiver.dispose();
    if (_ownsController) {
      _controller.dispose();
      _repository.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Temp Wallet',
      debugShowCheckedModeBanner: false,
      theme: WalletTheme.light(),
      darkTheme: WalletTheme.dark(),
      themeMode: ThemeMode.system,
      home: HomeScreen(
        controller: _controller,
        shareReceiver: _shareReceiver,
      ),
    );
  }
}
