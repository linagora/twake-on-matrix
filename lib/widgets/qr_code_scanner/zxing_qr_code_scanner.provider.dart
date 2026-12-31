import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/widgets/qr_code_scanner/zxing_qr_code_scanner.dart';
import 'package:twake_chat/widgets/qr_code_scanner/qr_code_scanner.dart';

part 'zxing_qr_code_scanner.provider.g.dart';

@riverpod
QrCodeScanner qrCodeScanner(Ref ref) => const ZxingQrCodeScanner();
