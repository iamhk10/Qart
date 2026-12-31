import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../firebase_config.dart';
import '../models/menu_item.dart';
import '../models/order.dart';
import '../models/restaurant.dart';
import '../models/table.dart';
import '../utils/validators.dart';

class NewRestaurant {
  const NewRestaurant({
    required this.slug,
    required this.name,
    required this.tagline,
    required this.phone,
    required this.address,
    required this.tableCount,
    required this.taxPercent,
    required this.serviceChargePercent,
    required this.enableTableTab,
  });

  final String slug;
  final String name;
  final String tagline;
  final String phone;
  final String address;
  final int tableCount;
  final double taxPercent;
  final double serviceChargePercent;
  final bool enableTableTab;
}

String newPin() => (1000 + Random.secure().nextInt(9000)).toString();

/// All Firestore, Functions and Storage access of the owner app.
class RestaurantRepository {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(region: AppConfig.functionsRegion);

  DocumentReference<Map<String, dynamic>> _restaurant(String rid) => _db.collection('restaurants').doc(rid);
  DocumentReference<Map<String, dynamic>> _config(String rid) =>
      _restaurant(rid).collection('private').doc('config');
  CollectionReference<Map<String, dynamic>> _items(String rid) => _restaurant(rid).collection('menuItems');
  CollectionReference<Map<String, dynamic>> _tables(String rid) => _restaurant(rid).collection('tables');

  // ---------------------------------------------------------------- onboarding

  Stream<String?> ownedRestaurantId(String uid) => _db
      .collection('owners')
      .doc(uid)
      .snapshots(includeMetadataChanges: true)
      // Wait for the server: an unsynced onboarding batch or an empty cache proves nothing.
      .where((s) => !s.metadata.hasPendingWrites && (s.exists || !s.metadata.isFromCache))
      .map((s) => s.data()?['restaurantId'] as String?)
      .distinct();

  Future<bool> isSlugFree(String slug) async =>
      !(await _restaurant(slug).get(const GetOptions(source: Source.server))).exists;

  Future<void> createRestaurant(String uid, NewRestaurant input) {
    final batch = _db.batch();
    final settings = RestaurantSettings(
      enableTableTab: input.enableTableTab,
      taxPercent: input.taxPercent,
      serviceChargePercent: input.serviceChargePercent,
    );
    batch.set(_restaurant(input.slug), {
      'slug': input.slug,
      'name': input.name,
      'tagline': input.tagline,
      'isOpen': true,
      'kitchenStatus': 'open',
      'phone': input.phone,
      'address': input.address,
      'currency': 'INR',
      'defaultPrepMinutes': 15,
      'settings': settings.toMap(),
      'activeOrderCounter': 0,
      'publicBaseUrl': '',
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_config(input.slug), {'ownerUid': uid, 'tablePin': newPin(), 'fcmTokens': <String>[]});
    batch.set(_db.collection('owners').doc(uid), {'restaurantId': input.slug});
    for (var i = 1; i <= input.tableCount; i++) {
      final no = tableNumber(i);
      batch.set(_tables(input.slug).doc(no), _newTable(no, 'Table $no', 4));
    }
    return batch.commit();
  }

  // ---------------------------------------------------------------- live data

  Stream<Restaurant?> restaurant(String rid) =>
      _restaurant(rid).snapshots().map((s) => s.exists ? Restaurant.fromMap(s.id, s.data()!) : null);

  Stream<String> tablePin(String rid) => _config(rid).snapshots().map((s) => s.data()?['tablePin'] as String? ?? '');

  Stream<List<MenuItem>> menu(String rid) => _items(rid)
      .snapshots()
      .map((s) => s.docs.map((d) => MenuItem.fromMap(d.id, d.data())).toList());

  Stream<List<DiningTable>> tables(String rid) => _tables(rid).snapshots().map((s) =>
      s.docs.map((d) => DiningTable.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => a.tableNo.compareTo(b.tableNo)));

  /// Orders of the last three days, newest first.
  Stream<List<CustomerOrder>> orders(String rid) => _db
      .collection('orders')
      .where('restaurantId', isEqualTo: rid)
      .where('createdAt', isGreaterThan: Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 3))))
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => CustomerOrder.fromMap(d.id, d.data())).toList());

  /// Every order on one table bill, however old.
  Stream<List<CustomerOrder>> sessionOrders(String rid, String sessionId) => _db
      .collection('orders')
      .where('restaurantId', isEqualTo: rid)
      .where('sessionId', isEqualTo: sessionId)
      .snapshots()
      .map((s) => s.docs.map((d) => CustomerOrder.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt)));

  Stream<List<TableSession>> openSessions(String rid) => _db
      .collection('tableSessions')
      .where('restaurantId', isEqualTo: rid)
      .where('status', whereIn: ['open', 'bill_requested'])
      .snapshots()
      .map((s) => s.docs.map((d) => TableSession.fromMap(d.id, d.data())).toList());

  Stream<List<ServiceRequest>> serviceRequests(String rid) => _db
      .collection('serviceRequests')
      .where('restaurantId', isEqualTo: rid)
      .where('status', isEqualTo: 'open')
      .snapshots()
      .map((s) => s.docs.map((d) => ServiceRequest.fromMap(d.id, d.data())).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt)));

  // ---------------------------------------------------------------- server actions

  Future<void> _call(String name, Map<String, dynamic> data) async {
    await _functions.httpsCallable(name).call<dynamic>(data);
  }

  Future<void> updateOrderStatus(String rid, String orderId, String status, {String reason = ''}) =>
      _call('updateOrderStatus', {'restaurantId': rid, 'orderId': orderId, 'status': status, 'reason': reason});

  Future<void> markItemUnavailable(String rid, String orderId, int lineIndex, {required bool soldOut}) =>
      _call('markOrderItemUnavailable',
          {'restaurantId': rid, 'orderId': orderId, 'lineIndex': lineIndex, 'markDishSoldOut': soldOut});

  Future<void> setAvailability(String rid, String itemId, bool available,
          {String reason = '', String again = ''}) =>
      _call('toggleDishAvailability', {
        'restaurantId': rid,
        'itemId': itemId,
        'isAvailable': available,
        'unavailableReason': reason,
        'availableAgainAt': again,
      });

  Future<void> adjustPlates(String rid, String itemId, {int? delta, int? setTo}) =>
      _call('adjustBatchQty', {'restaurantId': rid, 'itemId': itemId, 'delta': delta, 'setTo': setTo});

  Future<void> settleSession(String rid, String sessionId) =>
      _call('settleTableSession', {'restaurantId': rid, 'sessionId': sessionId});

  Future<void> settleTable(String rid, String tableNo) =>
      _call('settleTableSession', {'restaurantId': rid, 'tableNo': tableNo});

  Future<void> settleOrder(String rid, String orderId) =>
      _call('settleTableSession', {'restaurantId': rid, 'orderId': orderId});

  // ---------------------------------------------------------------- owner writes

  Future<void> setKitchenState(String rid, KitchenState state) => _restaurant(rid).update({
        'isOpen': state != KitchenState.closed,
        'kitchenStatus': switch (state) {
          KitchenState.open => 'open',
          KitchenState.busy => 'busy',
          KitchenState.closed => 'paused',
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> updateRestaurant(String rid, Map<String, dynamic> changes) =>
      _restaurant(rid).update({...changes, 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> setTablePin(String rid, String pin) => _config(rid).update({'tablePin': pin});

  Future<void> addDeviceToken(String rid, String token) =>
      _config(rid).update({'fcmTokens': FieldValue.arrayUnion([token])});

  Future<void> removeDeviceToken(String rid, String token) =>
      _config(rid).update({'fcmTokens': FieldValue.arrayRemove([token])});

  Future<void> resolveRequest(String requestId) => _db
      .collection('serviceRequests')
      .doc(requestId)
      .update({'status': 'resolved', 'resolvedAt': FieldValue.serverTimestamp()});

  String newItemId(String rid) => _items(rid).doc().id;

  Future<void> createItem(String rid, MenuItem item, {required bool isAvailable, int? remainingQty}) =>
      _items(rid).doc(item.id).set({
        ...item.toEditableMap(),
        'isAvailable': isAvailable && (!item.isBatch || (remainingQty ?? 0) > 0),
        'remainingQty': item.isBatch ? remainingQty ?? 0 : null,
        'autoSoldOut': false,
        'dishRequestCount': 0,
      });

  Future<void> updateItem(String rid, MenuItem item) => _items(rid).doc(item.id).update({
        ...item.toEditableMap(),
        if (!item.isBatch) 'remainingQty': null,
      });

  Future<void> deleteItem(String rid, MenuItem item) async {
    await _items(rid).doc(item.id).delete();
    await deleteImage(item.imageUrl);
  }

  Future<void> resetRequestCount(String rid, String itemId) => _items(rid).doc(itemId).update({'dishRequestCount': 0});

  Future<String> uploadDishImage(String rid, String itemId, Uint8List bytes, String contentType) async {
    final name = '$itemId-${DateTime.now().millisecondsSinceEpoch}';
    final ref = FirebaseStorage.instance.ref('restaurants/$rid/menu/$name');
    await ref.putData(bytes, SettableMetadata(contentType: contentType, cacheControl: 'public,max-age=31536000'));
    return ref.getDownloadURL();
  }

  /// Best effort: a photo that cannot be removed must not block the dish.
  Future<void> deleteImage(String url) async {
    if (url.isEmpty) return;
    try {
      await FirebaseStorage.instance.refFromURL(url).delete();
    } catch (_) {
      // Already gone, or not a Storage URL.
    }
  }

  Map<String, dynamic> _newTable(String no, String label, int capacity) => {
        'tableNo': no,
        'label': label,
        'capacity': capacity,
        'isActive': true,
        'currentSessionId': null,
        'status': 'free',
      };

  Future<void> addTable(String rid, String no, String label, int capacity) async {
    final ref = _tables(rid).doc(no);
    if ((await ref.get()).exists) throw StateError('Table $no already exists.');
    await ref.set(_newTable(no, label, capacity));
  }

  Future<void> updateTable(String rid, String no, {required String label, required int capacity, required bool active}) =>
      _tables(rid).doc(no).update({'label': label, 'capacity': capacity, 'isActive': active});

  Future<void> deleteTable(String rid, String no) => _tables(rid).doc(no).delete();
}
