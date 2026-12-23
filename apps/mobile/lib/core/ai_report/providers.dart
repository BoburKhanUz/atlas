import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import 'data/ai_report_repository.dart';
import 'domain/ai_report.dart';
import 'presentation/ai_report_controller.dart';

final aiReportRepositoryProvider = Provider<AiReportRepository>(
  (ref) => AiReportRepository(ref.watch(atlasApiClientProvider)),
);

/// One report, per reported object: lives while its sheet is open, so each
/// opening starts afresh.
final aiReportControllerProvider = NotifierProvider.autoDispose
    .family<AiReportController, AiReportState, AiReportTarget>(AiReportController.new);
