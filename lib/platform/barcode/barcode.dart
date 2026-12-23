/// Barcodes for packaged food: check digits, the Open Food Facts lookup and
/// the products the user typed in, behind small interfaces so screens and
/// tests never touch a real camera or network.
library;

export 'src/barcode_camera.dart';
export 'src/barcode_memory.dart';
export 'src/gtin.dart';
export 'src/known_food_products.dart';
export 'src/open_food_facts.dart';
export 'src/product.dart';
