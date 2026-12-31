import 'parse.dart';

class DiningTable {
  const DiningTable({
    required this.tableNo,
    required this.label,
    required this.capacity,
    required this.isActive,
    required this.currentSessionId,
    required this.status,
  });

  factory DiningTable.fromMap(String id, Map<String, dynamic> m) => DiningTable(
        tableNo: id,
        label: str(m['label'], 'Table $id'),
        capacity: integer(m['capacity'], 4),
        isActive: flag(m['isActive'], true),
        currentSessionId: str(m['currentSessionId']),
        status: str(m['status'], 'free'),
      );

  final String tableNo;
  final String label;
  final int capacity;
  final bool isActive;
  final String currentSessionId;
  final String status;

  bool get isFree => status == 'free';
  String get statusLabel =>
      switch (status) { 'occupied' => 'Occupied', 'bill_requested' => 'Bill Requested', _ => 'Free' };
}

class TableSession {
  const TableSession({
    required this.id,
    required this.tableNo,
    required this.sessionCode,
    required this.status,
    required this.runningTotal,
    required this.openedAt,
  });

  factory TableSession.fromMap(String id, Map<String, dynamic> m) => TableSession(
        id: id,
        tableNo: str(m['tableNo']),
        sessionCode: str(m['sessionCode']),
        status: str(m['status'], 'open'),
        runningTotal: dbl(m['runningTotal']),
        openedAt: date(m['openedAt']) ?? DateTime.now(),
      );

  final String id;
  final String tableNo;
  final String sessionCode;
  final String status;
  final double runningTotal;
  final DateTime openedAt;
}

class ServiceRequest {
  const ServiceRequest({required this.id, required this.tableNo, required this.type, required this.createdAt});

  factory ServiceRequest.fromMap(String id, Map<String, dynamic> m) => ServiceRequest(
        id: id,
        tableNo: str(m['tableNo']),
        type: str(m['type']),
        createdAt: date(m['createdAt']) ?? DateTime.now(),
      );

  final String id;
  final String tableNo;
  final String type;
  final DateTime createdAt;

  String get message => switch (type) {
        'request_bill' => 'Table $tableNo requested the bill',
        'water' => 'Table $tableNo asked for water',
        _ => 'Table $tableNo called a waiter',
      };
}
