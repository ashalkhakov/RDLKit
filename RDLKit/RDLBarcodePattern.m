/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLBarcodePattern.h"
// Hidden: an application with a copy of its own keeps to it.
#pragma GCC visibility push(hidden)
#include "qrcodegen/qrcodegen.c"
#include "zint/common.c"
#include "zint/reedsol.c"
#include "zint/code.c"
#include "zint/2of5inter.c"
#include "zint/2of5inter_based.c"
#include "zint/dmatrix.c"
#include "zint/aztec.c"
#include "zint/pdf417.c"
// gs1.c's, the one function of it the ITF-14 needs: the rest is GS1 data this kit does not read.
INTERNAL char zint_gs1_check_digit(const unsigned char source[], const int length) {
  int count = 0;
  int factor = length & 1 ? 3 : 1;
  for (int i = 0; i < length; i++) {
    count += factor * z_ctoi(source[i]);
    factor ^= 0x02;
  }
  return z_itoc((10 - (count % 10)) % 10);
}
#pragma GCC visibility pop

// The quiet zones the standards ask for, in modules: ISO/IEC 18004 and ISO/IEC 15417.
static const NSInteger kRDLQRQuietZone = 4;
static const NSInteger kRDLCode128QuietZone = 10;
// ISO/IEC 16388, GS1 (ITF-14), ISO/IEC 16022, ISO/IEC 15438; an Aztec code needs none.
static const NSInteger kRDLCode39QuietZone = 10;
static const NSInteger kRDLITF14QuietZone = 10;
static const NSInteger kRDLDataMatrixQuietZone = 1;
static const NSInteger kRDLPDF417QuietZone = 2;
// UTF-8's ECI, for a 2D code of text Latin-1 cannot hold.
static const int kRDLUTF8ECI = 26;

// How far short of the next dot a dark part stops, in dots. A PDF's coordinates are rounded, to 1/256 pt by cairo, and
// a printer's filter may paint every dot a shape touches: an edge a hair past its dot would make each bar a dot wider.
static const CGFloat kRDLDotClearance = 0.02;

RDLBarcodeSymbology RDLBarcodeSymbologyFromString(NSString *s) {
  for (RDLBarcodeSymbology symbology = RDLBarcodeSymbologyQRCode; symbology <= RDLBarcodeSymbologyPDF417; symbology++)
    if ([s isEqualToString:RDLStringFromBarcodeSymbology(symbology)])
      return symbology;
  return RDLBarcodeSymbologyUnspecified;
}

NSString *RDLStringFromBarcodeSymbology(RDLBarcodeSymbology symbology) {
  switch (symbology) {
  case RDLBarcodeSymbologyQRCode:
    return @"QrCode";
  case RDLBarcodeSymbologyCode128:
    return @"BarCode128";
  case RDLBarcodeSymbologyCode39:
    return @"BarCode39";
  case RDLBarcodeSymbologyITF14:
    return @"ITF-14";
  case RDLBarcodeSymbologyDataMatrix:
    return @"DataMatrix";
  case RDLBarcodeSymbologyAztec:
    return @"AztecCode";
  case RDLBarcodeSymbologyPDF417:
    return @"Pdf417";
  case RDLBarcodeSymbologyUnspecified:
    break;
  }
  return nil;
}

NSString *RDLTitleOfBarcodeSymbology(RDLBarcodeSymbology symbology) {
  switch (symbology) {
  case RDLBarcodeSymbologyQRCode:
    return @"QR Code";
  case RDLBarcodeSymbologyCode128:
    return @"Code 128";
  case RDLBarcodeSymbologyCode39:
    return @"Code 39";
  case RDLBarcodeSymbologyITF14:
    return @"ITF-14";
  case RDLBarcodeSymbologyDataMatrix:
    return @"Data Matrix";
  case RDLBarcodeSymbologyAztec:
    return @"Aztec Code";
  case RDLBarcodeSymbologyPDF417:
    return @"PDF417";
  case RDLBarcodeSymbologyUnspecified:
    break;
  }
  return nil;
}

NSString *RDLTextPropertyOfBarcodeSymbology(RDLBarcodeSymbology symbology) {
  return symbology == RDLBarcodeSymbologyITF14 ? @"ITF14" : @"Code";
}

#pragma mark - Code 128

// Widths of bar, space, bar, space, bar, space, by symbol value.
static const char *const kRDLCode128Widths[] = {
    "212222", "222122", "222221", "121223", "121322", "131222", "122213", "122312", "132212", "221213",
    "221312", "231212", "112232", "122132", "122231", "113222", "123122", "123221", "223211", "221132",
    "221231", "213212", "223112", "312131", "311222", "321122", "321221", "312212", "322112", "322211",
    "212123", "212321", "232121", "111323", "131123", "131321", "112313", "132113", "132311", "211313",
    "231113", "231311", "112133", "112331", "132131", "113123", "113321", "133121", "313121", "211331",
    "231131", "213113", "213311", "213131", "311123", "311321", "331121", "312113", "312311", "332111",
    "314111", "221411", "431111", "111224", "111422", "121124", "121421", "141122", "141221", "112214",
    "112412", "122114", "122411", "142112", "142211", "241211", "221114", "413111", "241112", "134111",
    "111242", "121142", "121241", "114212", "124112", "124211", "411212", "421112", "421211", "212141",
    "214121", "412121", "111143", "111341", "131141", "114113", "114311", "411113", "411311", "113141",
    "114131", "311141", "411131", "211412", "211214", "211232", "2331112"};

enum {
  kRDLCode128ToC = 99,
  kRDLCode128ToB = 100,
  kRDLCode128StartB = 104,
  kRDLCode128StartC = 105,
  kRDLCode128Stop = 106,
};

static NSUInteger RDLDigitsFrom(NSString *text, NSUInteger i) {
  NSUInteger n = 0;
  while (i + n < [text length] && [text characterAtIndex:i + n] >= '0' && [text characterAtIndex:i + n] <= '9')
    n++;
  return n;
}

// Set B's printable ASCII, and set C, two digits a symbol, where a run of digits is long enough to repay the switch.
static NSArray<NSNumber *> *RDLCode128Symbols(NSString *text) {
  NSUInteger length = [text length];
  if (length == 0)
    return nil;
  for (NSUInteger i = 0; i < length; i++)
    if ([text characterAtIndex:i] < ' ' || [text characterAtIndex:i] > 126)
      return nil;
  NSUInteger leading = RDLDigitsFrom(text, 0);
  BOOL inC = leading >= 4 || (leading == 2 && length == 2);
  NSMutableArray<NSNumber *> *symbols = [NSMutableArray arrayWithObject:@(inC ? kRDLCode128StartC : kRDLCode128StartB)];
  NSUInteger i = 0;
  while (i < length) {
    NSUInteger digits = RDLDigitsFrom(text, i);
    if (inC && digits >= 2) {
      [symbols addObject:@([[text substringWithRange:NSMakeRange(i, 2)] integerValue])];
      i += 2;
      continue;
    }
    if (inC) {
      [symbols addObject:@(kRDLCode128ToB)];
      inC = NO;
    } else if (digits % 2 == 0 && (digits >= 6 || (digits >= 4 && i + digits == length))) {
      [symbols addObject:@(kRDLCode128ToC)];
      inC = YES;
      continue;
    }
    [symbols addObject:@([text characterAtIndex:i] - ' ')];
    i++;
  }
  NSInteger sum = [symbols[0] integerValue];
  for (NSUInteger n = 1; n < [symbols count]; n++)
    sum += (NSInteger)n * [symbols[n] integerValue];
  [symbols addObject:@(sum % 103)];
  [symbols addObject:@(kRDLCode128Stop)];
  return symbols;
}

@implementation RDLBarcodePattern {
  NSData *_modules;  // a byte each, row by row
}

- (instancetype)initWithColumns:(NSInteger)columns rows:(NSInteger)rows modules:(NSData *)modules {
  return [self initWithColumns:columns rows:rows rowHeight:1 modules:modules];
}

- (instancetype)initWithColumns:(NSInteger)columns
                           rows:(NSInteger)rows
                      rowHeight:(NSInteger)rowHeight
                        modules:(NSData *)modules {
  self = [super init];
  if (self) {
    _columns = columns;
    _rows = rows;
    _rowHeight = rowHeight;
    _modules = modules;
  }
  return self;
}

+ (instancetype)patternOfText:(NSString *)text symbology:(RDLBarcodeSymbology)symbology {
  RDLBarcodePattern *pattern = nil;
  switch (symbology) {
  case RDLBarcodeSymbologyQRCode:
    pattern = [self QRPatternOfText:text];
    break;
  case RDLBarcodeSymbologyCode128:
    pattern = [self code128PatternOfText:text];
    break;
  case RDLBarcodeSymbologyCode39:
  case RDLBarcodeSymbologyITF14:
  case RDLBarcodeSymbologyDataMatrix:
  case RDLBarcodeSymbologyAztec:
  case RDLBarcodeSymbologyPDF417:
    pattern = [self zintPatternOfText:text symbology:symbology];
    break;
  case RDLBarcodeSymbologyUnspecified:
    break;
  }
  if (pattern) {
    pattern->_text = [text copy];
    pattern->_symbology = symbology;
  }
  return pattern;
}

// zint's encoders, called as its library calls them, with the symbol set up as ZBarcode_Create sets it.
+ (instancetype)zintPatternOfText:(NSString *)text symbology:(RDLBarcodeSymbology)symbology {
  BOOL bars = symbology == RDLBarcodeSymbologyCode39 || symbology == RDLBarcodeSymbologyITF14;
  // A Code 39 has no small letters; zint would say them as capitals, which is not the text.
  if (bars && ![text canBeConvertedToEncoding:NSASCIIStringEncoding])
    return nil;
  if (symbology == RDLBarcodeSymbologyCode39 &&
      [text rangeOfCharacterFromSet:[NSCharacterSet lowercaseLetterCharacterSet]].location != NSNotFound)
    return nil;
  // zint would pad a short one with zeros: a GTIN-14 is 13 digits and its check digit.
  if (symbology == RDLBarcodeSymbologyITF14 && [text length] != 13 && [text length] != 14)
    return nil;
  int eci = 0;
  NSData *bytes = [text dataUsingEncoding:NSISOLatin1StringEncoding];
  if (bytes == nil) {
    bytes = [text dataUsingEncoding:NSUTF8StringEncoding];
    eci = kRDLUTF8ECI;
  }
  if ([bytes length] == 0 || [bytes length] > ZINT_MAX_DATA_LEN)
    return nil;
  struct zint_symbol *symbol = calloc(1, sizeof(*symbol));
  if (symbol == NULL)
    return nil;
  symbol->scale = 1.0f;
  symbol->option_1 = -1;
  symbol->input_mode = DATA_MODE;
  symbol->warn_level = WARN_DEFAULT;
  NSMutableData *source = [NSMutableData dataWithData:bytes];
  [source increaseLengthBy:1];
  unsigned char *data = [source mutableBytes];
  int length = (int)[bytes length];
  struct zint_seg seg = {data, length, eci};
  int error = ZINT_ERROR;
  NSInteger quiet = 0;
  switch (symbology) {
  case RDLBarcodeSymbologyCode39:
    symbol->symbology = BARCODE_CODE39;
    error = zint_code39(symbol, data, length);
    quiet = kRDLCode39QuietZone;
    break;
  case RDLBarcodeSymbologyITF14:
    symbol->symbology = BARCODE_ITF14;
    error = zint_itf14(symbol, data, length);
    quiet = kRDLITF14QuietZone;
    break;
  case RDLBarcodeSymbologyDataMatrix:
    symbol->symbology = BARCODE_DATAMATRIX;
    symbol->option_3 = DM_SQUARE;
    error = zint_datamatrix(symbol, &seg, 1);
    quiet = kRDLDataMatrixQuietZone;
    break;
  case RDLBarcodeSymbologyAztec:
    symbol->symbology = BARCODE_AZTEC;
    error = zint_aztec(symbol, &seg, 1);
    break;
  case RDLBarcodeSymbologyPDF417:
    symbol->symbology = BARCODE_PDF417;
    error = zint_pdf417(symbol, &seg, 1);
    quiet = kRDLPDF417QuietZone;
    break;
  default:
    break;
  }
  RDLBarcodePattern *pattern = nil;
  if (error < ZINT_ERROR && symbol->rows > 0 && symbol->width > 0) {
    // A bar code's bars run the box's height, so its quiet zone is only at the sides.
    NSInteger across = symbol->width + 2 * quiet, down = bars ? 1 : symbol->rows + 2 * quiet;
    NSInteger top = bars ? 0 : quiet;
    NSMutableData *modules = [NSMutableData dataWithLength:(NSUInteger)(across * down)];
    uint8_t *m = [modules mutableBytes];
    for (int y = 0; y < (bars ? 1 : symbol->rows); y++)
      for (int x = 0; x < symbol->width; x++)
        m[(y + top) * across + x + quiet] = z_module_is_set(symbol, y, x) ? 1 : 0;
    // zint gives a PDF417's rows three modules' height, in the symbol's whole height.
    NSInteger rowHeight = bars ? 1 : MAX(1, lround(symbol->height / symbol->rows));
    pattern = [[self alloc] initWithColumns:across rows:down rowHeight:rowHeight modules:modules];
  }
  free(symbol);
  return pattern;
}

+ (instancetype)QRPatternOfText:(NSString *)text {
  const char *utf8 = [text UTF8String];
  if (utf8 == NULL || *utf8 == 0)
    return nil;
  NSMutableData *code = [NSMutableData dataWithLength:qrcodegen_BUFFER_LEN_MAX];
  NSMutableData *work = [NSMutableData dataWithLength:qrcodegen_BUFFER_LEN_MAX];
  if (!qrcodegen_encodeText(utf8, [work mutableBytes], [code mutableBytes], qrcodegen_Ecc_MEDIUM,
                            qrcodegen_VERSION_MIN, qrcodegen_VERSION_MAX, qrcodegen_Mask_AUTO, true))
    return nil;
  int size = qrcodegen_getSize([code bytes]);
  NSInteger across = size + 2 * kRDLQRQuietZone;
  NSMutableData *modules = [NSMutableData dataWithLength:(NSUInteger)(across * across)];
  uint8_t *m = [modules mutableBytes];
  for (int y = 0; y < size; y++)
    for (int x = 0; x < size; x++)
      m[(y + kRDLQRQuietZone) * across + x + kRDLQRQuietZone] = qrcodegen_getModule([code bytes], x, y);
  return [[self alloc] initWithColumns:across rows:across modules:modules];
}

+ (instancetype)code128PatternOfText:(NSString *)text {
  NSArray<NSNumber *> *symbols = RDLCode128Symbols(text);
  if (symbols == nil)
    return nil;
  NSMutableData *modules = [NSMutableData dataWithLength:(NSUInteger)kRDLCode128QuietZone];
  for (NSNumber *symbol in symbols) {
    uint8_t dark = 1;
    for (const char *w = kRDLCode128Widths[[symbol integerValue]]; *w; w++, dark = !dark)
      for (int n = 0; n < *w - '0'; n++)
        [modules appendBytes:&dark length:1];
  }
  [modules increaseLengthBy:(NSUInteger)kRDLCode128QuietZone];
  RDLBarcodePattern *pattern = [[self alloc] initWithColumns:(NSInteger)[modules length] rows:1 modules:modules];
  pattern->_symbols = [symbols copy];
  return pattern;
}

- (BOOL)isDarkAtColumn:(NSInteger)column row:(NSInteger)row {
  if (column < 0 || row < 0 || column >= _columns || row >= _rows)
    return NO;
  return ((const uint8_t *)[_modules bytes])[row * _columns + column] != 0;
}

- (NSArray<NSValue *> *)rectsInBox:(NSRect)box dotsPerUnit:(CGFloat)dots {
  BOOL bars = _rows == 1;
  CGFloat module = NSWidth(box) / _columns;
  if (!bars)
    module = MIN(module, NSHeight(box) / (_rows * _rowHeight));
  // A hair over, so a box made for a whole number of dots is not a dot short.
  CGFloat whole = dots > 0 ? floor(module * dots + 0.001) : 0;
  if (whole >= 1)
    module = whole / dots;
  CGFloat x0 = NSMidX(box) - module * _columns / 2;
  CGFloat height = bars ? NSHeight(box) : module * _rowHeight;
  CGFloat y0 = bars ? NSMinY(box) : NSMidY(box) - height * _rows / 2;
  if (whole >= 1) {
    x0 = round(x0 * dots) / dots;
    y0 = round(y0 * dots) / dots;
    if (bars)
      height = floor(height * dots + 0.001) / dots;
  }
  CGFloat clear = whole >= 1 ? kRDLDotClearance / dots : 0;
  NSMutableArray<NSValue *> *rects = [NSMutableArray array];
  for (NSInteger row = 0; row < _rows; row++)
    for (NSInteger column = 0; column < _columns; column++) {
      NSInteger from = column;
      while ([self isDarkAtColumn:column row:row])
        column++;
      if (column > from)
        [rects addObject:[NSValue valueWithRect:NSInsetRect(NSMakeRect(x0 + from * module, y0 + row * height,
                                                                       (column - from) * module, height),
                                                            clear, clear)]];
    }
  return rects;
}

@end
