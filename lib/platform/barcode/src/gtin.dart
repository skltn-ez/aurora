/// Check digits for the four barcode shapes Aurora accepts: EAN-13, EAN-8,
/// UPC-A and UPC-E. A wrong read is ignored instead of being looked up.
library;

/// The barcode shapes the scanner accepts.
enum BarcodeKind { ean13, ean8, upcA, upcE }

/// What a read turned out to be, once its check digit passed.
final class ValidBarcode {
  const ValidBarcode(this.code, this.kind);

  /// The digits exactly as read, check digit included.
  final String code;
  final BarcodeKind kind;
}

/// The validated barcode, or null when [raw] is not one of the four shapes
/// with a correct check digit.
ValidBarcode? validateBarcode(String raw) {
  final String text = raw.trim();
  if (text.isEmpty || !_digitsOnly.hasMatch(text)) return null;
  switch (text.length) {
    case 8:
      if (_isGtin(text)) return ValidBarcode(text, BarcodeKind.ean8);
      if (_isUpcE(text)) return ValidBarcode(text, BarcodeKind.upcE);
      return null;
    case 12:
      return _isGtin(text) ? ValidBarcode(text, BarcodeKind.upcA) : null;
    case 13:
      return _isGtin(text) ? ValidBarcode(text, BarcodeKind.ean13) : null;
    default:
      return null;
  }
}

/// Just the digits when they pass, for callers that do not need the shape.
String? validateBarcodeDigits(String raw) => validateBarcode(raw)?.code;

final RegExp _digitsOnly = RegExp(r'^[0-9]+$');

bool _isGtin(String code) {
  final String data = code.substring(0, code.length - 1);
  return _checkDigit(data) == code.codeUnitAt(code.length - 1) - 0x30;
}

/// The number to look up. UPC-E is a short way to print a UPC-A number, and
/// food databases list the full one.
String lookupNumber(ValidBarcode barcode) => barcode.kind == BarcodeKind.upcE
    ? '${_expandUpcE(barcode.code)}${barcode.code[7]}'
    : barcode.code;

/// The GS1 check digit for [data], everything but the check digit.
int _checkDigit(String data) {
  var sum = 0;
  for (var i = 0; i < data.length; i++) {
    final int digit = data.codeUnitAt(i) - 0x30;
    // The rightmost data digit carries weight 3, then alternating.
    final bool weightThree = (data.length - i).isOdd;
    sum += digit * (weightThree ? 3 : 1);
  }
  return (10 - sum % 10) % 10;
}

/// UPC-E carries the check digit of its expanded UPC-A number, so the digit
/// computed for the expanded one must be the eighth.
bool _isUpcE(String code) {
  if (code[0] != '0' && code[0] != '1') return false;
  return _checkDigit(_expandUpcE(code)) == code.codeUnitAt(7) - 0x30;
}

/// The eleven UPC-A digits, without the check digit, behind a UPC-E [code].
String _expandUpcE(String code) {
  final String numberSystem = code[0];
  final String six = code.substring(1, 7);
  final String last = six[5];
  final String body;
  if ('012'.contains(last)) {
    body =
        '$numberSystem${six.substring(0, 2)}${last}0000${six.substring(2, 5)}';
  } else if (last == '3') {
    body = '$numberSystem${six.substring(0, 3)}00000${six.substring(3, 5)}';
  } else if (last == '4') {
    body = '$numberSystem${six.substring(0, 4)}00000${six[4]}';
  } else {
    body = '$numberSystem${six.substring(0, 5)}0000$last';
  }
  return body;
}
