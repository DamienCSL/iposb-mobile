import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/iposb_status_map.dart';
import '../../../hub_worker/data/datasources/hub_worker_api_datasource.dart';
import '../../../hub_worker/presentation/providers/hub_worker_providers.dart';
import 'pod_capture_sheet.dart';

/// Shows POD capture UI and submits to driver or ops API.
Future<bool> completePodDelivery({
  required BuildContext context,
  required WidgetRef ref,
  required String cnNo,
  String? defaultRecipientName,
  required bool useOpsScan,
  String? originLoc,
  String? destinationLoc,
  bool requireCodAmount = false,
  double? expectedCodAmt,
}) async {
  final capture = await showPodCaptureSheet(
    context,
    cnNo: cnNo,
    defaultRecipientName: defaultRecipientName,
    requireCodAmount: requireCodAmount,
    expectedCodAmt: expectedCodAmt,
  );
  if (capture == null || !context.mounted) return false;

  try {
    final ds = ref.read(hubWorkerApiDataSourceProvider);
    if (useOpsScan) {
      await ds.submitPodViaOps(
        cnNo: cnNo,
        photoBase64: capture.photoBase64,
        recipientName: capture.recipientName,
        note: capture.note,
        codAmount: capture.codAmount,
        locId: IposbStatusMap.defaultLocForStatus(
          IposbStatusMap.delivered,
          origin: originLoc,
          dest: destinationLoc,
        ),
      );
    } else {
      await ds.submitPod(
        cnNo: cnNo,
        photoBase64: capture.photoBase64,
        recipientName: capture.recipientName,
        note: capture.note,
        codAmount: capture.codAmount,
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('POD failed: $e')),
      );
    }
    return false;
  }
}

/// Convenience when only [HubWorkerApiDataSource] is available (batch scan screen).
Future<bool> completePodDeliveryWithApi({
  required BuildContext context,
  required HubWorkerApiDataSource api,
  required String cnNo,
  required PodCaptureResult capture,
  required bool useOpsScan,
  String? originLoc,
  String? destinationLoc,
}) async {
  try {
    if (useOpsScan) {
      await api.submitPodViaOps(
        cnNo: cnNo,
        photoBase64: capture.photoBase64,
        recipientName: capture.recipientName,
        note: capture.note,
        codAmount: capture.codAmount,
        locId: IposbStatusMap.defaultLocForStatus(
          IposbStatusMap.delivered,
          origin: originLoc,
          dest: destinationLoc,
        ),
      );
    } else {
      await api.submitPod(
        cnNo: cnNo,
        photoBase64: capture.photoBase64,
        recipientName: capture.recipientName,
        note: capture.note,
        codAmount: capture.codAmount,
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('POD failed: $e')),
      );
    }
    return false;
  }
}

bool jobRequiresCodAtPod(Map<String, dynamic> job) {
  final isCod = job['isCod'] == true ||
      (job['payMode']?.toString().toUpperCase() == 'COD');
  if (!isCod) return false;
  final status = job['codStatus']?.toString().toUpperCase();
  return status != 'COLLECTED' &&
      status != 'REMITTED' &&
      status != 'SETTLED';
}

double? jobExpectedCodAmt(Map<String, dynamic> job) {
  final raw = job['expectedAmt'] ?? job['cashAmt'];
  if (raw is num) return raw.toDouble();
  return double.tryParse('$raw');
}
