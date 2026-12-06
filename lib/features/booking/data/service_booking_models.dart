/// النتيجة المسترجعة من استدعاء إضافة خدمة إلى السلة / الحجز (POST /booking/addToCart)
class AddToCartResult {
  final int status;
  final String? bookingCode;
  final String? url;
  final String? message;
  final dynamic errors;
  final Map<String, dynamic> raw;

  const AddToCartResult({
    required this.status,
    this.bookingCode,
    this.url,
    this.message,
    this.errors,
    this.raw = const {},
  });

  bool get isSuccess => status == 1;

  factory AddToCartResult.fromJson(Map<String, dynamic> json) {
    String? code = json['booking_code']?.toString() ?? json['code']?.toString();
    if (code == null && json['data'] is Map) {
      final dataMap = json['data'] as Map;
      code = dataMap['booking_code']?.toString() ?? dataMap['code']?.toString();
    }

    final rawStatus = json['status'];
    final int parsedStatus = (rawStatus == 1 || rawStatus == true || rawStatus == '1')
        ? 1
        : 0;

    return AddToCartResult(
      status: parsedStatus,
      bookingCode: code,
      url: json['url']?.toString(),
      message: json['message'] is String ? json['message'] as String : null,
      errors: json['errors'] ?? (json['message'] is! String ? json['message'] : null),
      raw: json,
    );
  }
}

/// نتيجة إرسال استفسار حول الخدمة (POST /booking/addEnquiry)
class EnquiryResult {
  final bool isSuccess;
  final String message;
  final Map<String, dynamic> raw;

  const EnquiryResult({
    required this.isSuccess,
    required this.message,
    this.raw = const {},
  });

  factory EnquiryResult.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final isOk = status == 1 || status == true || status == '1';
    return EnquiryResult(
      isSuccess: isOk,
      message: json['message']?.toString() ?? (isOk ? 'تم إرسال استفسارك بنجاح' : 'فشل إرسال الاستفسار'),
      raw: json,
    );
  }
}

/// نتيجة إتمام الحجز والدفع (POST /booking/doCheckout أو POST /cart/checkout)
class BookingCheckoutResult {
  final dynamic status;
  final String? orderCode;
  final String? message;
  final String? redirectUrl;
  final Map<String, dynamic>? payment;
  final Map<String, dynamic> raw;

  const BookingCheckoutResult({
    this.status,
    this.orderCode,
    this.message,
    this.redirectUrl,
    this.payment,
    this.raw = const {},
  });

  bool get isSuccess {
    if (status == 1 || status == true || status == '1') return true;
    if (status == 'processing' || status == 'unpaid' || status == 'paid' || status == 'completed') return true;
    if (orderCode != null && orderCode!.isNotEmpty) return true;
    if (redirectUrl != null && redirectUrl!.isNotEmpty) return true;
    return false;
  }

  factory BookingCheckoutResult.fromJson(Map<String, dynamic> json) {
    // EdfaPay, Moyasar or external browser payment redirect url
    String? redirect = json['url']?.toString() ??
        json['payment_url']?.toString() ??
        json['redirect_url']?.toString() ??
        json['redirect']?.toString();

    Map<String, dynamic>? paymentMap;
    if (json['payment'] is Map) {
      paymentMap = (json['payment'] as Map).cast<String, dynamic>();
      if (paymentMap['url'] != null) {
        redirect = paymentMap['url']?.toString();
      } else if (paymentMap['redirect_url'] != null) {
        redirect = paymentMap['redirect_url']?.toString();
      }
    }

    if (redirect == null && json['data'] is Map) {
      final dataMap = (json['data'] as Map).cast<String, dynamic>();
      redirect = dataMap['url']?.toString() ??
          dataMap['payment_url']?.toString() ??
          dataMap['redirect_url']?.toString() ??
          dataMap['redirect']?.toString();
      if (redirect == null && dataMap['payment'] is Map) {
        final p = (dataMap['payment'] as Map).cast<String, dynamic>();
        redirect = p['url']?.toString() ?? p['redirect_url']?.toString();
      }
    }

    final code = json['order_code']?.toString() ??
        json['code']?.toString() ??
        (json['data'] is Map
            ? (json['data']['order_code']?.toString() ??
                json['data']['code']?.toString())
            : null);

    return BookingCheckoutResult(
      status: json['status'],
      orderCode: code,
      message: json['message']?.toString(),
      redirectUrl: redirect,
      payment: paymentMap,
      raw: json,
    );
  }
}

// ==========================================
// 1. طلبات حجز الجولات السياحية (Tour)
// ==========================================
class TourBookingRequest {
  final int serviceId;
  final String startDate; // Y-m-d
  final int? guests; // للتسعير البسيط
  final Map<String, int>? personTypes; // للتسعير بفئات التذاكر: {"0": 2, "1": 1}
  final Map<String, int>? extraPrice; // الإضافات وخيارات النقل: {"0": 1, "2": 1}

  const TourBookingRequest({
    required this.serviceId,
    required this.startDate,
    this.guests,
    this.personTypes,
    this.extraPrice,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'service_id': serviceId,
      'service_type': 'tour',
      'start_date': startDate,
    };
    if (guests != null) map['guests'] = guests;
    if (personTypes != null && personTypes!.isNotEmpty) {
      map['person_types'] = personTypes!.map((k, v) => MapEntry(k, {'number': v}));
    }
    if (extraPrice != null && extraPrice!.isNotEmpty) {
      map['extra_price'] = extraPrice!.map((k, v) => MapEntry(k, {'enable': v}));
    }
    return map;
  }
}

// ==========================================
// 2. طلبات حجز السيارات (Car)
// ==========================================
enum CarBookingType { daily, trip }

class CarRentalBookingRequest {
  final int serviceId;
  final String startDate; // Y-m-d
  final String endDate; // Y-m-d
  final int number; // عدد السيارات (افتراضي: 1)
  final String? pickUp;
  final String? dropOff;
  final Map<String, int>? extraPrice; // {"0": 1}

  const CarRentalBookingRequest({
    required this.serviceId,
    required this.startDate,
    required this.endDate,
    this.number = 1,
    this.pickUp,
    this.dropOff,
    this.extraPrice,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'service_id': serviceId,
      'service_type': 'car',
      'start_date': startDate,
      'end_date': endDate,
      'number': number,
    };
    if (pickUp != null && pickUp!.isNotEmpty) map['pick_up'] = pickUp;
    if (dropOff != null && dropOff!.isNotEmpty) map['drop_off'] = dropOff;
    if (extraPrice != null && extraPrice!.isNotEmpty) {
      map['extra_price'] = extraPrice!.map((k, v) => MapEntry(k, {'enable': v}));
    }
    return map;
  }
}

class CarTripBookingRequest {
  final int serviceId;
  final int tripRouteId;
  final String date; // Y-m-d
  final int number; // افتراضي: 1

  const CarTripBookingRequest({
    required this.serviceId,
    required this.tripRouteId,
    required this.date,
    this.number = 1,
  });

  Map<String, dynamic> toJson() => {
        'service_id': serviceId,
        'service_type': 'car',
        'booking_type': 'trip',
        'trip_route_id': tripRouteId,
        'start_date': date,
        'end_date': date,
        'number': number,
      };
}

// ==========================================
// 3. طلبات حجز الفعاليات (Event)
// ==========================================
class EventTicketBookingRequest {
  final int serviceId;
  final String startDate; // Y-m-d
  final Map<String, int> ticketTypes; // {"0": 2, "1": 1}

  const EventTicketBookingRequest({
    required this.serviceId,
    required this.startDate,
    required this.ticketTypes,
  });

  Map<String, dynamic> toJson() => {
        'service_id': serviceId,
        'service_type': 'event',
        'start_date': startDate,
        'ticket_types': ticketTypes.map((k, v) => MapEntry(k, {'number': v})),
      };
}

class EventTimeSlotBookingRequest {
  final int serviceId;
  final String startDate; // Y-m-d
  final List<String> selectStartTime; // ["09:00", "10:00"]

  const EventTimeSlotBookingRequest({
    required this.serviceId,
    required this.startDate,
    required this.selectStartTime,
  });

  Map<String, dynamic> toJson() => {
        'service_id': serviceId,
        'service_type': 'event',
        'start_date': startDate,
        'select_start_time': selectStartTime,
      };
}

// ==========================================
// 4. طلبات حجز المتاحف (Museum)
// ==========================================
class MuseumTicketBookingRequest {
  final int serviceId;
  final String startDate; // Y-m-d
  final Map<String, int> ticketTypes; // {"0": 2, "1": 1}
  final int? guideProfileId; // اختياري أو إلزامي بحسب إعدادات المتحف

  const MuseumTicketBookingRequest({
    required this.serviceId,
    required this.startDate,
    required this.ticketTypes,
    this.guideProfileId,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'service_id': serviceId,
      'service_type': 'museum',
      'start_date': startDate,
      'ticket_types': ticketTypes.map((k, v) => MapEntry(k, {'number': v})),
    };
    if (guideProfileId != null) {
      map['guide_profile_id'] = guideProfileId;
    }
    return map;
  }
}

class MuseumTimeSlotBookingRequest {
  final int serviceId;
  final String startDate; // Y-m-d
  final List<String> selectStartTime; // ["09:00", "10:00"]

  const MuseumTimeSlotBookingRequest({
    required this.serviceId,
    required this.startDate,
    required this.selectStartTime,
  });

  Map<String, dynamic> toJson() => {
        'service_id': serviceId,
        'service_type': 'museum',
        'start_date': startDate,
        'select_start_time': selectStartTime,
      };
}

// ==========================================
// 5. طلبات شراء منتجات المتجر (Shop / Product)
// ==========================================
class ProductBookingRequest {
  final int serviceId;
  final int qty;
  final int? variationId;
  final List<int>? termIds;

  const ProductBookingRequest({
    required this.serviceId,
    this.qty = 1,
    this.variationId,
    this.termIds,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'service_id': serviceId,
      'service_type': 'product',
      'qty': qty,
    };
    if (variationId != null) map['variation_id'] = variationId;
    if (termIds != null && termIds!.isNotEmpty) map['term_ids'] = termIds;
    return map;
  }
}

// ==========================================
// 6. طلب إرسال استفسار عن خدمة (Add Enquiry)
// ==========================================
class ServiceEnquiryRequest {
  final int serviceId;
  final String serviceType;
  final String name;
  final String email;
  final String phone;
  final String message;

  const ServiceEnquiryRequest({
    required this.serviceId,
    required this.serviceType,
    required this.name,
    required this.email,
    required this.phone,
    required this.message,
  });

  Map<String, dynamic> toJson() => {
        'service_id': serviceId,
        'service_type': serviceType,
        'name': name,
        'email': email,
        'phone': phone,
        'message': message,
      };
}

// ==========================================
// 7. إتمام ودفع حجز خدمة فردية (Single Booking Checkout)
// ==========================================
class BookingCheckoutRequest {
  final String code; // booking_code الصادر من addToCart
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String country; // e.g. "SA"
  final int termConditions; // 1
  final String paymentGateway; // "offline", "moyasar", "edfapay"
  final double? credit;
  final String? customerNotes;

  const BookingCheckoutRequest({
    required this.code,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    this.country = 'SA',
    this.termConditions = 1,
    required this.paymentGateway,
    this.credit,
    this.customerNotes,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'code': code,
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'phone': phone,
      'country': country,
      'term_conditions': termConditions,
      'payment_gateway': paymentGateway,
    };
    if (credit != null) map['credit'] = credit;
    if (customerNotes != null && customerNotes!.isNotEmpty) {
      map['customer_notes'] = customerNotes;
    }
    return map;
  }
}

// ==========================================
// 8. إتمام شراء كل عناصر السلة دفعة واحدة (Multi-item Cart Checkout)
// ==========================================
class CartCheckoutRequest {
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? address;
  final String? note;
  final String paymentGateway; // "offline", "moyasar", "edfapay"
  final String? couponCode;

  const CartCheckoutRequest({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    this.address,
    this.note,
    required this.paymentGateway,
    this.couponCode,
  });

  CartCheckoutRequest copyWith({
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? address,
    String? note,
    String? paymentGateway,
    String? couponCode,
  }) {
    return CartCheckoutRequest(
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      note: note ?? this.note,
      paymentGateway: paymentGateway ?? this.paymentGateway,
      couponCode: couponCode ?? this.couponCode,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'phone': phone,
      'payment_gateway': paymentGateway,
    };
    if (address != null && address!.trim().isNotEmpty) {
      map['address'] = address!.trim();
    }
    if (note != null && note!.trim().isNotEmpty) {
      map['note'] = note!.trim();
    }
    if (couponCode != null && couponCode!.trim().isNotEmpty) {
      map['coupon_code'] = couponCode!.trim();
    }
    return map;
  }
}

