import 'package:aurora/platform/barcode/barcode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('EAN-13 with a good check digit passes', () {
    final ValidBarcode? barcode = validateBarcode('4006381333931');
    expect(barcode, isNotNull);
    expect(barcode!.kind, BarcodeKind.ean13);
    expect(barcode.code, '4006381333931');
  });

  test('EAN-13 with a wrong check digit is ignored', () {
    expect(validateBarcode('4006381333932'), isNull);
    expect(validateBarcode('4006381333930'), isNull);
  });

  test('EAN-8 passes only with its own check digit', () {
    expect(validateBarcode('96385074')!.kind, BarcodeKind.ean8);
    expect(validateBarcode('96385075'), isNull);
  });

  test('UPC-A passes with 12 digits', () {
    final ValidBarcode? barcode = validateBarcode('036000291452');
    expect(barcode, isNotNull);
    expect(barcode!.kind, BarcodeKind.upcA);
  });

  test('UPC-E expands to UPC-A for its check digit', () {
    final ValidBarcode? barcode = validateBarcode('04210007');
    expect(barcode, isNotNull);
    expect(barcode!.kind, BarcodeKind.upcE);
    expect(validateBarcode('04210006'), isNull);
  });

  test('UPC-E is looked up under its full UPC-A number', () {
    expect(lookupNumber(validateBarcode('04210007')!), '042000001007');
    expect(lookupNumber(validateBarcode('4006381333931')!), '4006381333931');
    // The full number carries the same check digit.
    expect(validateBarcode('042000001007'), isNotNull);
  });

  test('anything but digits of a known length is ignored', () {
    expect(validateBarcode(''), isNull);
    expect(validateBarcode('1234567890'), isNull);
    expect(validateBarcode('400638133393a'), isNull);
    expect(validateBarcode('4006 3813 3393 1'), isNull);
    expect(validateBarcode('12345678901234'), isNull);
  });

  test('surrounding spaces do not change a good read', () {
    expect(validateBarcodeDigits(' 96385074 '), '96385074');
  });
}
