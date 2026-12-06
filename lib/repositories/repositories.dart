import '../core/api_client.dart';
import '../models/models.dart';
import '../utils/formatters.dart';

final _api = ApiClient.instance;

List<Map<String, dynamic>> _list(dynamic v) =>
    (v as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/* ============================ catalog / providers ============================ */
class CatalogRepository {
  static Future<({List<ServiceCategory> categories, bool freeMode})> categories() async {
    final r = await _api.get('/categories');
    return (
      categories: _list(r['categories']).map(ServiceCategory.fromJson).toList(),
      freeMode: r['freeMode'] == true,
    );
  }

  static Future<List<ProviderCard>> searchProviders({
    int? categoryId,
    String? q,
    String? location,
    String? experience,
    double? minRating,
    bool availableOnly = false,
    String sort = 'recommended',
    double? lat,
    double? lng,
    int limit = 30,
  }) async {
    final r = await _api.get('/providers', query: {
      'categoryId': categoryId,
      'q': q,
      'location': location,
      'experience': experience,
      'minRating': minRating,
      'available': availableOnly ? 'true' : null,
      'sort': sort,
      'lat': lat,
      'lng': lng,
      'limit': limit,
    });
    return _list(r['providers']).map(ProviderCard.fromJson).toList();
  }

  static Future<Map<String, dynamic>> providerProfile(int id) => _api.get('/providers/$id');

  static Future<Map<String, dynamic>> terms(String audience) async => (await _api.get('/terms/$audience'))['terms'];
}

/* ============================ provider self-service ============================ */
class ProviderRepository {
  static Future<Map<String, dynamic>> register({
    required Map<String, String> fields,
    required String cnicFront,
    required String cnicBack,
    required String selfie,
    String? profilePicture,
  }) =>
      _api.multipart('POST', '/providers/register', fields: fields, files: [
        UploadFile('cnicFront', cnicFront),
        UploadFile('cnicBack', cnicBack),
        UploadFile('selfie', selfie),
        if (profilePicture != null) UploadFile('profilePicture', profilePicture),
      ]);

  static Future<Map<String, dynamic>> me() => _api.get('/providers/me');
  static Future<void> update(Map<String, dynamic> body) => _api.put('/providers/me', body: body);
  static Future<Map<String, dynamic>> activateService() => _api.post('/providers/me/activate-service');

  static Future<List<Map<String, dynamic>>> services() async => _list((await _api.get('/providers/me/services'))['services']);
  static Future<void> addService(String title, num price, String unit) =>
      _api.post('/providers/me/services', body: {'title': title, 'price': price, 'unit': unit});
  static Future<void> updateService(int id, String title, num price, String unit, bool active) =>
      _api.put('/providers/me/services/$id', body: {'title': title, 'price': price, 'unit': unit, 'isActive': active});
  static Future<void> deleteService(int id) => _api.delete('/providers/me/services/$id');
}

/* ============================ orders ============================ */
class OrderRepository {
  static Future<Map<String, dynamic>> create({required Map<String, String> fields, List<String> images = const []}) =>
      _api.multipart('POST', '/orders', fields: fields, files: images.map((p) => UploadFile('images', p)).toList());

  static Future<List<OrderModel>> list({required String role, String? status}) async {
    final r = await _api.get('/orders', query: {'role': role, 'status': status});
    return _list(r['orders']).map((o) => OrderModel(o)).toList();
  }

  static Future<OrderModel> get(int id) async => OrderModel(Map<String, dynamic>.from((await _api.get('/orders/$id'))['order']));
  static Future<void> accept(int id, {num? amount}) => _api.post('/orders/$id/accept', body: {'amount': amount});
  static Future<void> reject(int id, String reason) => _api.post('/orders/$id/reject', body: {'reason': reason});
  static Future<void> start(int id) => _api.post('/orders/$id/start');
  static Future<Map<String, dynamic>> complete(int id, num amount) => _api.post('/orders/$id/complete', body: {'amount': amount});
  static Future<void> cancel(int id, String reason) => _api.post('/orders/$id/cancel', body: {'reason': reason});
  static Future<void> review(int orderId, int stars, String comment) =>
      _api.post('/reviews', body: {'orderId': orderId, 'stars': stars, 'comment': comment});
}

/* ============================ chat ============================ */
class ChatRepository {
  static Future<List<Map<String, dynamic>>> chats() async => _list((await _api.get('/chats'))['chats']);
  static Future<Map<String, dynamic>> messages(int orderId, {int after = 0}) =>
      _api.get('/chats/$orderId/messages', query: {'after': after});
  static Future<ChatMessage> send(int orderId, {String? body, String? imagePath}) async {
    final r = imagePath != null
        ? await _api.multipart('POST', '/chats/$orderId/messages',
            fields: {if (body != null && body.isNotEmpty) 'body': body}, files: [UploadFile('image', imagePath)])
        : await _api.post('/chats/$orderId/messages', body: {'body': body});
    return ChatMessage.fromJson(Map<String, dynamic>.from(r['message']));
  }

  static Future<void> markRead(int orderId) => _api.post('/chats/$orderId/read');
}

/* ============================ notifications / complaints / AI ============================ */
class NotificationRepository {
  static Future<({List<AppNotification> items, int unread})> list() async {
    final r = await _api.get('/notifications');
    return (items: _list(r['notifications']).map(AppNotification.fromJson).toList(), unread: toInt(r['unread']));
  }

  static Future<void> markRead(int id) => _api.post('/notifications/$id/read');
  static Future<void> markAllRead() => _api.post('/notifications/read-all');
}

class ComplaintRepository {
  static Future<void> submit({required String subject, required String description, int? orderId, String? imagePath}) =>
      _api.multipart('POST', '/complaints',
          fields: {'subject': subject, 'description': description, if (orderId != null) 'orderId': '$orderId'},
          files: [if (imagePath != null) UploadFile('image', imagePath)]);
  static Future<List<Map<String, dynamic>>> mine() async => _list((await _api.get('/complaints/mine'))['complaints']);
}

class AiRepository {
  static Future<({String answer, bool demo})> ask(List<Map<String, String>> messages) async {
    final r = await _api.post('/ai/chat', body: {'messages': messages});
    return (answer: (r['answer'] ?? '').toString(), demo: r['demo'] == true);
  }
}

/* ============================ wallet ============================ */
class WalletRepository {
  static Future<Map<String, dynamic>> wallet() => _api.get('/wallet');
  static Future<List<PaymentAccount>> paymentAccounts() async =>
      _list((await _api.get('/wallet/payment-accounts'))['accounts']).map((e) => PaymentAccount(e)).toList();
  static Future<Map<String, dynamic>> submitTopUp({
    required int accountId,
    required num amount,
    required String transactionId,
    required String receiptPath,
  }) =>
      _api.multipart('POST', '/wallet/topups',
          fields: {'accountId': '$accountId', 'amount': '$amount', 'transactionId': transactionId},
          files: [UploadFile('receipt', receiptPath)]);
}

/* ============================ admin ============================ */
class AdminRepository {
  static Map<String, String> _pw(String password) => {'X-Admin-Password': password};

  static Future<Map<String, dynamic>> stats() => _api.get('/admin/stats', admin: true);

  // providers
  static Future<List<Map<String, dynamic>>> providers({String? status, String? q}) async =>
      _list((await _api.get('/admin/providers', query: {'status': status, 'q': q}, admin: true))['providers']);
  static Future<Map<String, dynamic>> provider(int id) => _api.get('/admin/providers/$id', admin: true);
  static Future<void> setProviderStatus(int id, String status, {String? reason, int? blockDays}) =>
      _api.post('/admin/providers/$id/status', admin: true, body: {'status': status, 'reason': reason, 'blockDays': blockDays});
  static Future<Map<String, dynamic>> deleteProvider(int id, String password) =>
      _api.delete('/admin/providers/$id', admin: true, headers: _pw(password));

  // users
  static Future<List<Map<String, dynamic>>> users({String? q, bool reported = false}) async =>
      _list((await _api.get('/admin/users', query: {'q': q, 'reported': reported ? 'true' : null}, admin: true))['users']);
  static Future<Map<String, dynamic>> user(int id) => _api.get('/admin/users/$id', admin: true);
  static Future<void> setUserStatus(int id, String status) =>
      _api.post('/admin/users/$id/status', admin: true, body: {'status': status});
  static Future<void> reviewReport(int id, {bool lift = false}) =>
      _api.post('/admin/users/$id/review-report', admin: true, body: {'liftChatRestriction': lift});

  // services / categories
  static Future<List<ServiceCategory>> categories() async =>
      _list((await _api.get('/admin/categories', admin: true))['categories']).map(ServiceCategory.fromJson).toList();
  static Future<void> saveCategory({int? id, required Map<String, dynamic> body}) => id == null
      ? _api.post('/admin/categories', admin: true, body: body)
      : _api.put('/admin/categories/$id', admin: true, body: body);
  static Future<Map<String, dynamic>> deleteCategory(int id) => _api.delete('/admin/categories/$id', admin: true);

  // settings
  static Future<Map<String, dynamic>> settings() => _api.get('/admin/settings', admin: true);
  static Future<void> setCommission(num pct, String password) =>
      _api.put('/admin/settings/commission', admin: true, body: {'percentage': pct}, headers: _pw(password));
  static Future<void> setFreeMode(bool enabled, String? untilIso, String password) =>
      _api.put('/admin/settings/free-mode', admin: true, body: {'enabled': enabled, 'until': untilIso}, headers: _pw(password));
  static Future<void> setGeneral(Map<String, dynamic> body) => _api.put('/admin/settings/general', admin: true, body: body);

  // payment accounts
  static Future<List<PaymentAccount>> paymentAccounts() async =>
      _list((await _api.get('/admin/payment-accounts', admin: true))['accounts']).map((e) => PaymentAccount(e)).toList();
  static Future<List<Map<String, dynamic>>> paymentAccountHistory() async =>
      _list((await _api.get('/admin/payment-accounts/history', admin: true))['history']);
  static Future<void> savePaymentAccount({int? id, required Map<String, String> fields, String? qrPath, required String password}) =>
      _api.multipart(id == null ? 'POST' : 'PUT', id == null ? '/admin/payment-accounts' : '/admin/payment-accounts/$id',
          admin: true, fields: fields, files: [if (qrPath != null) UploadFile('qrCode', qrPath)], headers: _pw(password));
  static Future<void> setAccountActive(int id, bool active, String password) =>
      _api.post('/admin/payment-accounts/$id/active', admin: true, body: {'active': active}, headers: _pw(password));
  static Future<void> setAccountDefault(int id, String password) =>
      _api.post('/admin/payment-accounts/$id/default', admin: true, headers: _pw(password));
  static Future<void> deleteAccount(int id, String password) =>
      _api.delete('/admin/payment-accounts/$id', admin: true, headers: _pw(password));

  // top-ups
  static Future<List<Map<String, dynamic>>> topups(String status) async =>
      _list((await _api.get('/admin/topups', query: {'status': status}, admin: true))['topups']);
  static Future<void> approveTopUp(int id, String password) =>
      _api.post('/admin/topups/$id/approve', admin: true, headers: _pw(password));
  static Future<void> rejectTopUp(int id, String reason, String password) =>
      _api.post('/admin/topups/$id/reject', admin: true, body: {'reason': reason}, headers: _pw(password));

  // complaints, orders, logs, terms
  static Future<List<Map<String, dynamic>>> complaints({String? status}) async =>
      _list((await _api.get('/admin/complaints', query: {'status': status}, admin: true))['complaints']);
  static Future<void> updateComplaint(int id, String status, String note) =>
      _api.put('/admin/complaints/$id', admin: true, body: {'status': status, 'adminNote': note});
  static Future<List<Map<String, dynamic>>> orders({String? status}) async =>
      _list((await _api.get('/admin/orders', query: {'status': status}, admin: true))['orders']);
  static Future<List<Map<String, dynamic>>> auditLogs() async => _list((await _api.get('/admin/audit-logs', admin: true))['logs']);
  static Future<List<Map<String, dynamic>>> moderationLogs() async =>
      _list((await _api.get('/admin/moderation-logs', admin: true))['logs']);
  static Future<void> publishTerms(String audience, String version, String content) =>
      _api.post('/admin/terms', admin: true, body: {'audience': audience, 'version': version, 'content': content});
}
