/// Elapsed-time formatting for the board header and scores.
extension AppInt on int {
  /// This many seconds as `mm:ss`, or `hh:mm:ss` from one hour up.
  String secondsFormatted() {
    final hours = this ~/ 3600;
    final minutes = (this % 3600) ~/ 60;
    final seconds = this % 60;
    final time = '${minutes.twoDigits()}:${seconds.twoDigits()}';
    if (hours > 0) {
      return '${hours.twoDigits()}:$time';
    }
    return time;
  }

  /// This integer padded to two digits.
  String twoDigits() {
    if (this < 10) {
      return '0$this';
    }
    return '$this';
  }
}
