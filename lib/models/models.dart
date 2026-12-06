import '../utils/formatters.dart';

class ProviderSummary {
  final int id;
  final String status;
  final int categoryId;
  final String categoryName;
  final String? blockedUntil;
  ProviderSummary({required this.id, required this.status, required this.categoryId, required this.categoryName, this.blockedUntil});
  factory ProviderSummary.fromJson(Map<String, dynamic> j) => ProviderSummary(
        id: toInt(j['id']),
        status: j['status'] ?? 'Pending',
        categoryId: toInt(j['categoryId']),
        categoryName: j['categoryName'] ?? '',
        blockedUntil: j['blockedUntil']?.toString(),
      );
  bool get isApproved => status == 'Approved';
}

class AppUser {
  final int id;
  final String fullName;
  final String email;
  final String? phone;
  final String? profilePicture;
  final bool emailVerified;
  final bool hasPassword;
  final String status;
  final ProviderSummary? provider;
  final bool customerTermsAccepted;
  final bool providerTermsAccepted;

  AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    this.phone,
    this.profilePicture,
    required this.emailVerified,
    required this.hasPassword,
    required this.status,
    this.provider,
    required this.customerTermsAccepted,
    required this.providerTermsAccepted,
  });

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: toInt(j['id']),
        fullName: j['fullName'] ?? '',
        email: j['email'] ?? '',
        phone: j['phone'],
        profilePicture: j['profilePicture'],
        emailVerified: toBool(j['emailVerified']),
        hasPassword: toBool(j['hasPassword']),
        status: j['status'] ?? 'Active',
        provider: j['provider'] is Map<String, dynamic> ? ProviderSummary.fromJson(j['provider']) : null,
        customerTermsAccepted: toBool(j['customerTermsAccepted']),
        providerTermsAccepted: toBool(j['providerTermsAccepted']),
      );

  String get firstName => fullName.split(' ').first;
}

/// An admin-managed service (category) with the provider top-up price.
class ServiceCategory {
  final int id;
  final String name;
  final String? description;
  final String iconName;
  final num providerTopUpPrice;
  final bool isActive;
  final int providerCount;
  final int sortOrder;
  ServiceCategory({
    required this.id,
    required this.name,
    this.description,
    required this.iconName,
    required this.providerTopUpPrice,
    this.isActive = true,
    this.providerCount = 0,
    this.sortOrder = 0,
  });
  factory ServiceCategory.fromJson(Map<String, dynamic> j) => ServiceCategory(
        id: toInt(j['Id']),
        name: j['Name'] ?? '',
        description: j['Description'],
        iconName: j['IconName'] ?? 'build',
        providerTopUpPrice: toNum(j['ProviderTopUpPrice']),
        isActive: j['IsActive'] == null ? true : toBool(j['IsActive']),
        providerCount: toInt(j['ProviderCount']),
        sortOrder: toInt(j['SortOrder']),
      );
}

class ProviderCard {
  final int id;
  final String name;
  final String? picture;
  final String category;
  final String experience;
  final String location;
  final bool available;
  final double rating;
  final int reviews;
  final double? distanceKm;
  final num? startingPrice;
  ProviderCard({
    required this.id,
    required this.name,
    this.picture,
    required this.category,
    required this.experience,
    required this.location,
    required this.available,
    required this.rating,
    required this.reviews,
    this.distanceKm,
    this.startingPrice,
  });
  factory ProviderCard.fromJson(Map<String, dynamic> j) => ProviderCard(
        id: toInt(j['Id']),
        name: j['FullName'] ?? '',
        picture: j['ProfilePicture'],
        category: j['CategoryName'] ?? '',
        experience: j['Experience'] ?? '',
        location: j['ServiceLocation'] ?? '',
        available: toBool(j['IsAvailable']),
        rating: toNum(j['Rating']).toDouble(),
        reviews: toInt(j['Reviews']),
        distanceKm: j['DistanceKm'] == null ? null : toNum(j['DistanceKm']).toDouble(),
        startingPrice: j['StartingPrice'] == null ? null : toNum(j['StartingPrice']),
      );
}

class OrderModel {
  final Map<String, dynamic> raw;
  OrderModel(this.raw);
  int get id => toInt(raw['Id']);
  String get status => raw['Status'] ?? 'Pending';
  String get category => raw['CategoryName'] ?? '';
  String get customerName => raw['CustomerName'] ?? '';
  String get providerName => raw['ProviderName'] ?? '';
  String? get customerPicture => raw['CustomerPicture'];
  String? get providerPicture => raw['ProviderPicture'];
  String get requirements => raw['Requirements'] ?? '';
  String get address => raw['Address'] ?? '';
  double? get lat => raw['Latitude'] == null ? null : toNum(raw['Latitude']).toDouble();
  double? get lng => raw['Longitude'] == null ? null : toNum(raw['Longitude']).toDouble();
  String get bookingDate => fmtDate(raw['BookingDate']);
  String get bookingTime => raw['BookingTime'] ?? '';
  num? get amount => raw['Amount'] == null ? null : toNum(raw['Amount']);
  String get role => raw['role'] ?? 'customer';
  int? get chatId => raw['ChatId'] == null ? null : toInt(raw['ChatId']);
  bool get reviewed => raw['ReviewId'] != null;
  String? get rejectReason => raw['RejectReason'];
  List<String> get images => (raw['images'] as List?)?.map((e) => e.toString()).toList() ?? [];
  String get createdAt => fmtDateTime(raw['CreatedAt']);
  bool get chatOpen => ['Accepted', 'InProgress', 'Completed'].contains(status);
}

class ChatMessage {
  final int id;
  final int senderId;
  final String? body;
  final String? imagePath;
  String status;
  final DateTime createdAt;
  ChatMessage({required this.id, required this.senderId, this.body, this.imagePath, required this.status, required this.createdAt});
  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: toInt(j['Id']),
        senderId: toInt(j['SenderId']),
        body: j['Body'],
        imagePath: j['ImagePath'],
        status: j['Status'] ?? 'Sent',
        createdAt: parseDate(j['CreatedAt']) ?? DateTime.now(),
      );
}

class AppNotification {
  final int id;
  final String title;
  final String body;
  final String type;
  final int? refId;
  bool isRead;
  final String createdAt;
  AppNotification({required this.id, required this.title, required this.body, required this.type, this.refId, required this.isRead, required this.createdAt});
  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: toInt(j['Id']),
        title: j['Title'] ?? '',
        body: j['Body'] ?? '',
        type: j['Type'] ?? '',
        refId: j['RefId'] == null ? null : toInt(j['RefId']),
        isRead: toBool(j['IsRead']),
        createdAt: j['CreatedAt']?.toString() ?? '',
      );
}

class PaymentAccount {
  final Map<String, dynamic> raw;
  PaymentAccount(this.raw);
  int get id => toInt(raw['Id']);
  String get method => raw['Method'] ?? '';
  String get methodLabel => method == 'BankTransfer' ? 'Bank Transfer' : method;
  String get holder => raw['AccountHolderName'] ?? '';
  String? get accountNumber => raw['AccountNumber'];
  String? get mobile => raw['MobileNumber'];
  String? get bank => raw['BankName'];
  String? get iban => raw['IBAN'];
  String? get branch => raw['BranchInfo'];
  String? get qr => raw['QrCodePath'];
  String? get instructions => raw['Instructions'];
  bool get isActive => toBool(raw['IsActive'] ?? true);
  bool get isDefault => toBool(raw['IsDefault']);
}

const experienceOptions = ['Less than 1 year', '1-3 years', '3-5 years', '5-10 years', 'More than 10 years'];
