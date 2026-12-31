import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Where a printed QR code leads: a table, or the takeaway counter when [tableNo] is null.
class QrTarget {
  const QrTarget({this.tableNo, required this.title});

  final String? tableNo;
  final String title;

  String url(String baseUrl, String slug) {
    final base = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final table = tableNo;
    return table == null ? '$base/r/$slug?mode=takeaway' : '$base/r/$slug?table=${Uri.encodeQueryComponent(table)}';
  }

  String get fileName => tableNo == null ? 'qr-takeaway' : 'qr-table-$tableNo';
}

/// The printable standee card. Always black on white so it scans well.
class QrStandee extends StatelessWidget {
  const QrStandee({super.key, required this.restaurantName, required this.title, required this.url});

  final String restaurantName;
  final String title;
  final String url;

  @override
  Widget build(BuildContext context) {
    const heading = TextStyle(color: Colors.black, fontSize: 24, fontWeight: FontWeight.bold);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black, width: 2)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text(restaurantName, style: heading, textAlign: TextAlign.center),
          Text(title, style: heading.copyWith(fontSize: 20), textAlign: TextAlign.center),
          QrImageView(data: url, version: QrVersions.auto, size: 220, backgroundColor: Colors.white),
          const Text(
            'Scan with your phone camera to see the menu and order.\nNo app needed.',
            style: TextStyle(color: Colors.black, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
