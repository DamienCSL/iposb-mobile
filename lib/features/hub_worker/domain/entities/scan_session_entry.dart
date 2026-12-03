import 'package:equatable/equatable.dart';

/// One parcel processed during a continuous scan session.
class ScanSessionEntry extends Equatable {
  const ScanSessionEntry({
    required this.cnNo,
    required this.scannedAt,
    this.recipientName,
    this.routeLabel,
    this.statusCode,
    this.statusLabel,
    this.customerLabel,
    this.success = true,
    this.errorMessage,
  });

  final String cnNo;
  final DateTime scannedAt;
  final String? recipientName;
  final String? routeLabel;
  final String? statusCode;
  final String? statusLabel;
  final String? customerLabel;
  final bool success;
  final String? errorMessage;

  @override
  List<Object?> get props => [
        cnNo,
        scannedAt,
        recipientName,
        routeLabel,
        statusCode,
        statusLabel,
        customerLabel,
        success,
        errorMessage,
      ];
}
