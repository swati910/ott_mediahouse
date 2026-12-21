import 'package:flutter/material.dart';
import 'package:media_house/device/utils/ResponsiveWidget.dart';

import '../../../../../data/models/response/short_detail_response.dart';
import 'add_short_master.dart';

/// Edit Mini Series (Short Master).
///
/// Uses the same stepped form as Add Mini Series / Upload Movie, prefilled
/// with every saved value (basic info, poster, languages and their audio
/// files, episode settings, cast and crew, trending), and saves through the
/// existing Update Short Master API plus the existing Cast APIs. Pops `true`
/// after a successful save.
class EditShortMasterDialog extends StatelessWidget {
  final int shortId;
  final ShortDetailModel shortDetailModel;

  const EditShortMasterDialog({
    super.key,
    required this.shortId,
    required this.shortDetailModel,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return SizedBox(
      width: ResponsiveWidget.isMobile(context)
          ? width * 0.95
          : (width * 0.5).clamp(560.0, 900.0),
      child: AddMiniSeriesForm(
        existing: shortDetailModel.id == null
            // Older callers passed the ID separately.
            ? (shortDetailModel..id = shortId)
            : shortDetailModel,
      ),
    );
  }
}
