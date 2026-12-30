enum CodePurpose { verify, reset }

/// A registration or password reset waiting for the emailed code.
class CodeRequest {
  const CodeRequest({
    required this.purpose,
    required this.email,
    required this.token,
    required this.resendAt,
  });

  final CodePurpose purpose;
  final String email;

  /// Held only by this device. The code does nothing without it.
  final String token;
  final DateTime resendAt;

  Map<String, String> toJson() => {
    'purpose': purpose.name,
    'email': email,
    'token': token,
    'resendAt': resendAt.toIso8601String(),
  };

  factory CodeRequest.fromJson(Map<String, dynamic> json) => CodeRequest(
    purpose: CodePurpose.values.byName(json['purpose'] as String),
    email: json['email'] as String,
    token: json['token'] as String,
    resendAt: DateTime.parse(json['resendAt'] as String),
  );
}
