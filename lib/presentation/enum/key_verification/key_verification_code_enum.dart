enum KeyVerificationCodeEnum {
  user,
  timeout,
  unexpectedMessage;

  String get code => switch (this) {
    KeyVerificationCodeEnum.user => 'm.user',
    KeyVerificationCodeEnum.timeout => 'm.timeout',
    KeyVerificationCodeEnum.unexpectedMessage => 'm.unexpected_message',
  };
}
