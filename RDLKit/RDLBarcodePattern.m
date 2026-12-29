/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLBarcodePattern.h"
// Hidden: an application with a copy of its own keeps to it.
#pragma GCC visibility push(hidden)
#include "qrcodegen/qrcodegen.c"
#pragma GCC visibility pop

// The quiet zones the standards ask for, in modules: ISO/IEC 18004 and ISO/IEC 15417.
static const NSInteger kRDLQRQuietZone = 4;
static const NSInteger kRDLCode128QuietZone = 10;

// How far short of the next dot a dark part stops, in dots. A PDF's coordinates are rounded, to 1/256 pt by cairo, and
// a printer's filter may paint every dot a shape touches: an edge a hair past its dot would make each bar a dot wider.
static const CGFloat kRDLDotClearance = 0.02;

RDLBarcodeSymbology RDLBarcodeSymbologyFromString(NSString *s) {
  if ([s isEqualToString:@"QrCode"])
    return RDLBarcodeSymbologyQRCode;
  if ([s isEqualToString:@"BarCode128"])
    return RDLBarcodeSymbologyCode128;
  return RDLBarcodeSymbologyUnspecified;
}

NSString *RDLStringFromBarcodeSymbology(RDLBarcodeSymbology symbology) {
  switch (symbology) {
  case RDLBarcodeSymbologyQRCode:
    return @"QrCode";
  case RDLBarcodeSymbologyCode128:
    return @"BarCode128";
  case RDLBarcodeSymbologyUnspecified:
    break;
  }
  return nil;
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
  self = [super init];
  if (self) {
    _columns = columns;
    _rows = rows;
    _modules = modules;
  }
  return self;
}

+ (instancetype)patternOfText:(NSString *)text symbology:(RDLBarcodeSymbology)symbology {
  switch (symbology) {
  case RDLBarcodeSymbologyQRCode:
    return [self QRPatternOfText:text];
  case RDLBarcodeSymbologyCode128:
    return [self code128PatternOfText:text];
  case RDLBarcodeSymbologyUnspecified:
    break;
  }
  return nil;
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
  return [[self alloc] initWithColumns:(NSInteger)[modules length] rows:1 modules:modules];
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
    module = MIN(module, NSHeight(box) / _rows);
  // A hair over, so a box made for a whole number of dots is not a dot short.
  CGFloat whole = dots > 0 ? floor(module * dots + 0.001) : 0;
  if (whole >= 1)
    module = whole / dots;
  CGFloat x0 = NSMidX(box) - module * _columns / 2;
  CGFloat height = bars ? NSHeight(box) : module;
  CGFloat y0 = bars ? NSMinY(box) : NSMidY(box) - module * _rows / 2;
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
