enum KeyVerificationCodeEnum {
  user,
  timeout;

  String get code => switch (this) {
    KeyVerificationCodeEnum.user => 'm.user',
    KeyVerificationCodeEnum.timeout => 'm.timeout',
  };
}
