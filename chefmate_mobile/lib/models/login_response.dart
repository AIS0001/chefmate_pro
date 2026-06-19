class LoginUser {
  final String type;
  final String uname;
  final String? shopId;
  final String? shopName;
  final String? planName;
  final String? userUuid;

  LoginUser({
    required this.type,
    required this.uname,
    this.shopId,
    this.shopName,
    this.planName,
    this.userUuid,
  });

  factory LoginUser.fromJson(Map<String, dynamic> json) {
    return LoginUser(
      type: (json['type'] as String? ?? '').toLowerCase(),
      uname: json['uname'] as String? ?? '',
      shopId: json['shop_id']?.toString(),
      shopName: json['shop_name'] as String?,
      planName: json['plan_name'] as String?,
      userUuid: json['user_uuid'] as String?,
    );
  }
}

class LoginResponse {
  final String token;
  final LoginUser user;

  LoginResponse({required this.token, required this.user});

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    return LoginResponse(
      token: json['token'] as String,
      user: LoginUser.fromJson(json['data'] as Map<String, dynamic>),
    );
  }
}
