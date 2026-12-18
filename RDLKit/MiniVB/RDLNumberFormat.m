#import "RDLNumber.h"
#import "RDLExpression.h"
#import "RDLKeptCulture.h"
#import <math.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import "RDLNumberInternal.h"

#pragma mark - Text of a Double

// A Double or a Single as .NET Framework writes one with no format: rounded
// to its significant digits, trailing zeros dropped, and 1E-05 or 1.5E+20 when
// the exponent is at most -5 or at least the digit count. CStr(0.1 + 0.2) is
// "0.3" there.
NSString *RDLGeneralNumberText(double d, int digits) {
  if (isnan(d))
    return @"NaN";
  if (isinf(d))
    return d > 0 ? @"Infinity" : @"-Infinity";
  if (d == 0)
    return @"0";
  char buffer[kRDLScientificTextCapacity];
  snprintf(buffer, sizeof buffer, "%.*e", digits - 1, fabs(d));
  NSString *scientific = [NSString stringWithUTF8String:buffer];
  NSRange e = [scientific rangeOfString:@"e"];
  long exponent = [[scientific substringFromIndex:e.location + 1] integerValue];
  NSString *figures = [[scientific substringToIndex:e.location] stringByReplacingOccurrencesOfString:@"."
                                                                                           withString:@""];
  NSUInteger end = [figures length];
  while (end > 1 && [figures characterAtIndex:end - 1] == '0')
    end -= 1;
  figures = [figures substringToIndex:end];
  NSString *sign = d < 0 ? @"-" : @"";
  if (exponent > kRDLLowestExponentWrittenScientific && exponent < digits) {
    if (exponent < 0) {
      NSString *zeros = [@"" stringByPaddingToLength:(NSUInteger)(-exponent - 1) withString:@"0" startingAtIndex:0];
      return [NSString stringWithFormat:@"%@0.%@%@", sign, zeros, figures];
    }
    NSUInteger whole = (NSUInteger)exponent + 1;
    if ([figures length] <= whole) {
      NSString *zeros = [@"" stringByPaddingToLength:whole - [figures length] withString:@"0" startingAtIndex:0];
      return [NSString stringWithFormat:@"%@%@%@", sign, figures, zeros];
    }
    return [NSString stringWithFormat:@"%@%@.%@", sign, [figures substringToIndex:whole],
                                      [figures substringFromIndex:whole]];
  }
  NSString *fraction = [figures length] > 1 ? [@"." stringByAppendingString:[figures substringFromIndex:1]] : @"";
  return [NSString stringWithFormat:@"%@%@%@E%@%02ld", sign, [figures substringToIndex:1], fraction,
                                    exponent < 0 ? @"-" : @"+", labs(exponent)];
}

#pragma mark - .NET's number formats

// A standard format is a letter and at most two digits of precision.
static const NSUInteger kRDLStandardFormatLengthLimit = 3;
static const NSInteger kRDLDefaultExponentDecimalDigits = 6;
// How many digits an exponent has at least: E+003 in E, E+03 in G and R.
static const NSUInteger kRDLExponentFormatDigits = 3;
static const NSUInteger kRDLGeneralExponentDigits = 2;
static const NSInteger kRDLDefaultGroupSize = 3;
// G's precision when none is given, by type, as .NET has it.
static const NSInteger kRDLShortGeneralDigits = 5;
static const NSInteger kRDLIntegerGeneralDigits = 10;
static const NSInteger kRDLLongGeneralDigits = 19;
static const NSInteger kRDLDecimalGeneralDigits = 29;
// The digits a Double and a Single are taken to where 15 and 7 are too few:
// R when those do not read back as the same number, and E and G asking for more.
static const NSInteger kRDLDoubleRoundTripDigits = 17;
static const NSInteger kRDLSingleRoundTripDigits = 9;

RDLNumberFormatKind RDLStandardNumberFormat(NSString *format, BOOL *upper, NSInteger *precision) {
  NSUInteger length = [format length];
  if (length == 0 || length > kRDLStandardFormatLengthLimit)
    return RDLNumberFormatKindUnspecified;
  unichar letter = [format characterAtIndex:0];
  if (!((letter >= 'A' && letter <= 'Z') || (letter >= 'a' && letter <= 'z')))
    return RDLNumberFormatKindUnspecified;
  for (NSUInteger i = 1; i < length; i++) {
    unichar c = [format characterAtIndex:i];
    if (c < '0' || c > '9')
      return RDLNumberFormatKindUnspecified;
  }
  *upper = letter >= 'A' && letter <= 'Z';
  *precision = length > 1 ? [[format substringFromIndex:1] integerValue] : -1;
  switch (letter | 0x20) {
  case 'c':
    return RDLNumberFormatKindCurrency;
  case 'd':
    return RDLNumberFormatKindDecimal;
  case 'e':
    return RDLNumberFormatKindExponent;
  case 'f':
    return RDLNumberFormatKindFixed;
  case 'g':
    return RDLNumberFormatKindGeneral;
  case 'n':
    return RDLNumberFormatKindNumber;
  case 'p':
    return RDLNumberFormatKindPercent;
  case 'r':
    return RDLNumberFormatKindRoundTrip;
  case 'x':
    return RDLNumberFormatKindHexadecimal;
  default:
    return RDLNumberFormatKindUnsupported;
  }
}

@implementation RDLNumberCulture

static NSNumberFormatter *RDLFormatterInStyle(NSLocale *locale, NSNumberFormatterStyle style) {
  NSNumberFormatter *f = [[NSNumberFormatter alloc] init];
  [f setFormatterBehavior:NSNumberFormatterBehavior10_4];
  f.locale = locale;
  f.numberStyle = style;
  return f;
}

// The minor units of an ISO 4217 currency -- the digits after the point a
// currency amount is written with. Cocoa's currency NSNumberFormatter reports
// this as its fraction digits; GNUstep's reports 0 for every currency and
// gives no pattern to read it from, so it is derived from the currency code.
// Two, but for the currencies that have none or three (the four-digit ones are
// funds, not cash, and do not arise here).
static NSInteger RDLCurrencyMinorUnits(NSString *code) {
  static NSSet *zero, *three;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    zero = [NSSet setWithArray:@[ @"BIF", @"CLP", @"DJF", @"GNF", @"ISK", @"JPY", @"KMF", @"KRW", @"PYG", @"RWF",
                                  @"UGX", @"VND", @"VUV", @"XAF", @"XOF", @"XPF" ]];
    three = [NSSet setWithArray:@[ @"BHD", @"IQD", @"JOD", @"KWD", @"LYD", @"OMR", @"TND" ]];
  });
  NSString *c = [code uppercaseString] ?: @"";
  if ([zero containsObject:c])
    return 0;
  if ([three containsObject:c])
    return 3;
  return 2;
}

// Made once per thread and locale, and handed out as a copy: making one sets
// up three of ICU's number formatters, and Format() asked for one each time it
// wrote a number -- once a cell for a column of amounts.
+ (instancetype)cultureForLocale:(NSLocale *)locale {
  return RDLKeptCulture(@"RDLNumberCultures", locale, @"", ^id<NSCopying> {
    return [self builtForLocale:locale];
  });
}

+ (instancetype)builtForLocale:(NSLocale *)locale {
  RDLNumberCulture *c = [[self alloc] init];
  NSNumberFormatter *decimal = RDLFormatterInStyle(locale, NSNumberFormatterDecimalStyle);
  c.decimalSeparator = [decimal.decimalSeparator length] ? decimal.decimalSeparator : @".";
  c.groupSeparator = decimal.groupingSeparator ?: @",";
  c.minusSign = [decimal.minusSign length] ? decimal.minusSign : @"-";
  c.plusSign = [decimal.plusSign length] ? decimal.plusSign : @"+";
  c.groupSize = decimal.groupingSize > 0 ? (NSInteger)decimal.groupingSize : kRDLDefaultGroupSize;
  c.secondaryGroupSize = (NSInteger)decimal.secondaryGroupingSize;
  NSNumberFormatter *currency = RDLFormatterInStyle(locale, NSNumberFormatterCurrencyStyle);
  c.currencySymbol = currency.currencySymbol ?: @"¤";
  // GNUstep's currency formatter reports 0 fraction digits and no pattern for
  // every currency; when it gives no pattern to trust, take the digits from
  // the currency code instead. (Cocoa gives a real pattern, so it is used.)
  c.currencyDigits = [currency.positiveFormat length]
                         ? (NSInteger)currency.maximumFractionDigits
                         : RDLCurrencyMinorUnits([locale objectForKey:NSLocaleCurrencyCode]);
  c.currencyPattern = [currency.positiveFormat length] ? currency.positiveFormat : @"¤#,##0.00";
  c.currencyNegativePattern = [currency.negativeFormat length] ? currency.negativeFormat
                                                               : [@"-" stringByAppendingString:c.currencyPattern];
  NSNumberFormatter *percent = RDLFormatterInStyle(locale, NSNumberFormatterPercentStyle);
  c.percentSymbol = percent.percentSymbol ?: @"%";
  c.perMilleSymbol = [percent.perMillSymbol length] ? percent.perMillSymbol : @"‰";
  c.percentPattern = [percent.positiveFormat length] ? percent.positiveFormat : @"#,##0%";
  c.percentNegativePattern = [percent.negativeFormat length] ? percent.negativeFormat
                                                             : [@"-" stringByAppendingString:c.percentPattern];
  return c;
}

- (id)copyWithZone:(NSZone *)zone {
  RDLNumberCulture *c = [[RDLNumberCulture allocWithZone:zone] init];
  c.decimalSeparator = self.decimalSeparator;
  c.groupSeparator = self.groupSeparator;
  c.minusSign = self.minusSign;
  c.plusSign = self.plusSign;
  c.currencySymbol = self.currencySymbol;
  c.percentSymbol = self.percentSymbol;
  c.perMilleSymbol = self.perMilleSymbol;
  c.currencyPattern = self.currencyPattern;
  c.currencyNegativePattern = self.currencyNegativePattern;
  c.percentPattern = self.percentPattern;
  c.percentNegativePattern = self.percentNegativePattern;
  c.currencyDigits = self.currencyDigits;
  c.groupSize = self.groupSize;
  c.secondaryGroupSize = self.secondaryGroupSize;
  return c;
}

@end

@implementation RDLFormatDigits
@end

static NSString *RDLZeros(NSInteger count) {
  return count > 0 ? [@"" stringByPaddingToLength:(NSUInteger)count withString:@"0" startingAtIndex:0] : @"";
}

// Plain digits with a point, "0012.50", as figures.
static RDLFormatDigits *RDLDigitsFromText(NSString *text, BOOL negative) {
  NSRange dot = [text rangeOfString:@"."];
  NSString *whole = dot.location == NSNotFound ? text : [text substringToIndex:dot.location];
  NSString *all = dot.location == NSNotFound ? text : [whole stringByAppendingString:[text substringFromIndex:dot.location + 1]];
  NSInteger point = (NSInteger)[whole length];
  NSUInteger start = 0, end = [all length];
  while (start < end && [all characterAtIndex:start] == '0') {
    start += 1;
    point -= 1;
  }
  while (end > start && [all characterAtIndex:end - 1] == '0')
    end -= 1;
  RDLFormatDigits *d = [[RDLFormatDigits alloc] init];
  d.figures = [all substringWithRange:NSMakeRange(start, end - start)];
  d.point = [d.figures length] ? point : 0;
  d.negative = negative && [d.figures length] > 0;
  return d;
}

// A number's figures: a whole number's and a Decimal's exactly, a Double's or
// a Single's to `significant` digits.
RDLFormatDigits *RDLDigitsOfNumber(RDLNumber *n, NSInteger significant) {
  if ([n isFloatingPoint]) {
    double v = [n doubleValue];
    char buffer[kRDLScientificTextCapacity];
    snprintf(buffer, sizeof buffer, "%.*e", (int)significant - 1, fabs(v));
    NSString *text = [NSString stringWithUTF8String:buffer];
    NSRange e = [text rangeOfString:@"e"];
    RDLFormatDigits *d = RDLDigitsFromText([text substringToIndex:e.location], v < 0);
    if ([d.figures length])
      d.point += [[text substringFromIndex:e.location + 1] integerValue];
    return d;
  }
  NSString *text = [n description];
  BOOL negative = [text hasPrefix:@"-"];
  return RDLDigitsFromText(negative ? [text substringFromIndex:1] : text, negative);
}

// The figures rounded to keep `keep` of them, halves away from zero, as .NET
// rounds for formatting. Keeping fewer than none leaves zero.
RDLFormatDigits *RDLDigitsRounded(RDLFormatDigits *d, NSInteger keep) {
  NSUInteger length = [d.figures length];
  if (keep >= (NSInteger)length)
    return d;
  RDLFormatDigits *r = [[RDLFormatDigits alloc] init];
  r.negative = d.negative;
  r.point = d.point;
  NSMutableString *kept = [NSMutableString string];
  if (keep >= 0) {
    [kept appendString:[d.figures substringToIndex:(NSUInteger)keep]];
    if ([d.figures characterAtIndex:(NSUInteger)keep] >= '5') {
      NSInteger i = keep - 1;
      while (i >= 0 && [kept characterAtIndex:(NSUInteger)i] == '9') {
        [kept replaceCharactersInRange:NSMakeRange((NSUInteger)i, 1) withString:@"0"];
        i -= 1;
      }
      if (i >= 0) {
        unichar next = (unichar)([kept characterAtIndex:(NSUInteger)i] + 1);
        [kept replaceCharactersInRange:NSMakeRange((NSUInteger)i, 1) withString:[NSString stringWithCharacters:&next length:1]];
      } else {
        [kept insertString:@"1" atIndex:0];
        r.point += 1;
      }
    }
  }
  NSUInteger end = [kept length];
  while (end > 0 && [kept characterAtIndex:end - 1] == '0')
    end -= 1;
  r.figures = [kept substringToIndex:end];
  if ([r.figures length] == 0) {
    r.negative = NO;
    r.point = 0;
  }
  return r;
}

static NSString *RDLWholeFigures(RDLFormatDigits *d) {
  NSUInteger length = [d.figures length];
  if (d.point <= 0)
    return @"0";
  if ((NSUInteger)d.point >= length)
    return [d.figures stringByAppendingString:RDLZeros(d.point - (NSInteger)length)];
  return [d.figures substringToIndex:(NSUInteger)d.point];
}

// Every figure after the point, with the zeros before the first of them.
static NSString *RDLFractionFigures(RDLFormatDigits *d) {
  NSUInteger length = [d.figures length];
  if (length == 0)
    return @"";
  if (d.point <= 0)
    return [RDLZeros(-d.point) stringByAppendingString:d.figures];
  return (NSUInteger)d.point >= length ? @"" : [d.figures substringFromIndex:(NSUInteger)d.point];
}

static NSString *RDLGrouped(NSString *whole, RDLNumberCulture *c) {
  NSMutableArray<NSString *> *groups = [NSMutableArray array];
  NSInteger end = (NSInteger)[whole length], size = c.groupSize;
  while (size > 0 && end > size) {
    [groups insertObject:[whole substringWithRange:NSMakeRange((NSUInteger)(end - size), (NSUInteger)size)] atIndex:0];
    end -= size;
    if (c.secondaryGroupSize > 0)
      size = c.secondaryGroupSize;
  }
  [groups insertObject:[whole substringToIndex:(NSUInteger)end] atIndex:0];
  return [groups componentsJoinedByString:c.groupSeparator];
}

// The figures in fixed notation to exactly `decimals` places, grouped or not.
NSString *RDLFixedFigures(RDLFormatDigits *d, NSInteger decimals, BOOL grouped, RDLNumberCulture *c) {
  NSString *whole = grouped ? RDLGrouped(RDLWholeFigures(d), c) : RDLWholeFigures(d);
  if (decimals <= 0)
    return whole;
  NSString *fraction = RDLFractionFigures(d);
  fraction = (NSInteger)[fraction length] >= decimals ? [fraction substringToIndex:(NSUInteger)decimals]
                                                      : [fraction stringByAppendingString:RDLZeros(decimals - (NSInteger)[fraction length])];
  return [NSString stringWithFormat:@"%@%@%@", whole, c.decimalSeparator, fraction];
}

// d.ddd: the first figure and the rest, padded to `decimals` or as they are.
static NSString *RDLMantissaFigures(RDLFormatDigits *d, NSInteger decimals, BOOL padded, RDLNumberCulture *c) {
  NSString *figures = [d.figures length] ? d.figures : @"0";
  NSString *rest = [figures substringFromIndex:1];
  if (padded)
    rest = (NSInteger)[rest length] >= decimals ? [rest substringToIndex:(NSUInteger)decimals]
                                                : [rest stringByAppendingString:RDLZeros(decimals - (NSInteger)[rest length])];
  return [rest length] ? [NSString stringWithFormat:@"%@%@%@", [figures substringToIndex:1], c.decimalSeparator, rest]
                       : [figures substringToIndex:1];
}

static NSString *RDLExponentFigures(NSInteger exponent, BOOL upper, NSUInteger minimumDigits, RDLNumberCulture *c) {
  NSString *digits = [NSString stringWithFormat:@"%ld", labs((long)exponent)];
  return [NSString stringWithFormat:@"%@%@%@%@", upper ? @"E" : @"e", exponent < 0 ? c.minusSign : c.plusSign,
                                    RDLZeros((NSInteger)minimumDigits - (NSInteger)[digits length]), digits];
}

// G's way of writing figures: fixed notation while the exponent is above -5
// and below the precision, 1.5E+20 otherwise.
static NSString *RDLGeneralFigures(RDLFormatDigits *d, NSInteger precision, BOOL upper, RDLNumberCulture *c) {
  NSInteger exponent = [d.figures length] ? d.point - 1 : 0;
  if (exponent > kRDLLowestExponentWrittenScientific && exponent < precision) {
    NSString *fraction = RDLFractionFigures(d);
    NSString *whole = RDLWholeFigures(d);
    return [fraction length] ? [NSString stringWithFormat:@"%@%@%@", whole, c.decimalSeparator, fraction] : whole;
  }
  return [RDLMantissaFigures(d, 0, NO, c) stringByAppendingString:RDLExponentFigures(exponent, upper, kRDLGeneralExponentDigits, c)];
}

NSString *RDLSigned(NSString *text, BOOL negative, RDLNumberCulture *c) {
  return negative ? [c.minusSign stringByAppendingString:text] : text;
}

// Figures put in one of the culture's patterns as the platform writes them --
// "¤#,##0.00", "#,##0.00 ¤", "-¤#,##0.00", "#,##0 %" -- with the culture's
// symbols where the pattern has their placeholders.
NSString *RDLInPattern(NSString *pattern, NSString *figures, BOOL negative, RDLNumberCulture *c) {
  NSCharacterSet *placeholders = [NSCharacterSet characterSetWithCharactersInString:@"#0"];
  NSRange first = [pattern rangeOfCharacterFromSet:placeholders];
  NSRange last = [pattern rangeOfCharacterFromSet:placeholders options:NSBackwardsSearch];
  if (first.location == NSNotFound)
    return RDLSigned(figures, negative, c);
  NSString *(^symbols)(NSString *) = ^NSString *(NSString *part) {
    part = [part stringByReplacingOccurrencesOfString:@"¤" withString:c.currencySymbol];
    part = [part stringByReplacingOccurrencesOfString:@"%" withString:c.percentSymbol];
    part = [part stringByReplacingOccurrencesOfString:@"-" withString:c.minusSign];
    return [part stringByReplacingOccurrencesOfString:@"'" withString:@""];
  };
  NSString *text = [NSString stringWithFormat:@"%@%@%@", symbols([pattern substringToIndex:first.location]), figures,
                                              symbols([pattern substringFromIndex:NSMaxRange(last)])];
  // A platform whose negative pattern is the positive one has said nothing
  // about the sign, so it goes in front.
  BOOL signs = [pattern rangeOfString:@"-"].location != NSNotFound || [pattern rangeOfString:@"("].location != NSNotFound;
  return negative && !signs ? RDLSigned(text, YES, c) : text;
}

static NSInteger RDLGeneralPrecisionOfType(RDLNumericType type) {
  switch (type) {
  case RDLNumericTypeShort:
    return kRDLShortGeneralDigits;
  case RDLNumericTypeInteger:
    return kRDLIntegerGeneralDigits;
  case RDLNumericTypeLong:
    return kRDLLongGeneralDigits;
  case RDLNumericTypeSingle:
    return kRDLSingleSignificantDigits;
  case RDLNumericTypeDecimal:
    return kRDLDecimalGeneralDigits;
  default:
    return kRDLDoubleSignificantDigits;
  }
}

// A number in one of .NET's standard formats, as .NET Framework writes it: a
// Double taken to 15 significant digits and a Single to 7 first (17 and 9 where
// the format asks for more), a whole number and a Decimal exactly; halves away
// from zero. D and X take only whole numbers and R only a Double or a Single,
// and a letter .NET does not know is refused. A Decimal in G with no precision
// is written as it is, its scale and all: 1.10D is "1.10".
NSString *RDLStandardNumberText(RDLNumber *n, RDLNumberFormatKind kind, BOOL upper, NSInteger precision,
                                       RDLNumberCulture *c, RDLNumberFailure *failure) {
  RDLNumericType type = [n type];
  BOOL integral = [n isWhole];
  BOOL single = type == RDLNumericTypeSingle;
  BOOL floating = [n isFloatingPoint];
  if (kind == RDLNumberFormatKindUnsupported) {
    RDLFail(failure, RDLNumberFailureInvalidFormatSpecifier);
    return nil;
  }
  if (floating && !isfinite([n doubleValue]))
    return [n description];
  NSInteger significant = single ? kRDLSingleSignificantDigits : kRDLDoubleSignificantDigits;
  NSInteger roundTrip = single ? kRDLSingleRoundTripDigits : kRDLDoubleRoundTripDigits;
  switch (kind) {
  case RDLNumberFormatKindDecimal: {
    if (!integral) {
      RDLFail(failure, RDLNumberFailureInvalidFormatSpecifier);
      return nil;
    }
    RDLFormatDigits *d = RDLDigitsOfNumber(n, 0);
    NSString *whole = RDLWholeFigures(d);
    return RDLSigned([RDLZeros(precision - (NSInteger)[whole length]) stringByAppendingString:whole], d.negative, c);
  }
  case RDLNumberFormatKindHexadecimal: {
    if (!integral) {
      RDLFail(failure, RDLNumberFailureInvalidFormatSpecifier);
      return nil;
    }
    // Two's complement, in the type's own width.
    uint64_t bits = (uint64_t)[n longLongValue];
    if (type == RDLNumericTypeShort)
      bits &= UINT16_MAX;
    else if (type == RDLNumericTypeInteger)
      bits &= UINT32_MAX;
    NSString *hex = [NSString stringWithFormat:upper ? @"%llX" : @"%llx", (unsigned long long)bits];
    return [RDLZeros(precision - (NSInteger)[hex length]) stringByAppendingString:hex];
  }
  case RDLNumberFormatKindRoundTrip: {
    if (!floating) {
      RDLFail(failure, RDLNumberFailureInvalidFormatSpecifier);
      return nil;
    }
    char buffer[kRDLScientificTextCapacity];
    snprintf(buffer, sizeof buffer, "%.*e", (int)significant - 1, [n doubleValue]);
    BOOL same = single ? strtof(buffer, NULL) == [n floatValue] : strtod(buffer, NULL) == [n doubleValue];
    NSInteger digits = same ? significant : roundTrip;
    RDLFormatDigits *d = RDLDigitsOfNumber(n, digits);
    return RDLSigned(RDLGeneralFigures(d, digits, YES, c), d.negative, c);
  }
  case RDLNumberFormatKindGeneral: {
    if (type == RDLNumericTypeDecimal && precision <= 0) {
      NSString *text = [[n description] stringByReplacingOccurrencesOfString:@"." withString:c.decimalSeparator];
      return [n isNegative] ? RDLSigned([text substringFromIndex:1], YES, c) : text;
    }
    NSInteger p = precision > 0 ? precision : RDLGeneralPrecisionOfType(type);
    RDLFormatDigits *d = RDLDigitsRounded(RDLDigitsOfNumber(n, p > significant ? roundTrip : significant), p);
    return RDLSigned(RDLGeneralFigures(d, p, upper, c), d.negative, c);
  }
  case RDLNumberFormatKindExponent: {
    NSInteger decimals = precision >= 0 ? precision : kRDLDefaultExponentDecimalDigits;
    RDLFormatDigits *d = RDLDigitsRounded(RDLDigitsOfNumber(n, decimals >= significant ? roundTrip : significant), decimals + 1);
    NSInteger exponent = [d.figures length] ? d.point - 1 : 0;
    NSString *text = [RDLMantissaFigures(d, decimals, YES, c)
        stringByAppendingString:RDLExponentFigures(exponent, upper, kRDLExponentFormatDigits, c)];
    return RDLSigned(text, d.negative, c);
  }
  default: {
    NSInteger decimals = precision >= 0                               ? precision
                         : kind == RDLNumberFormatKindCurrency ? c.currencyDigits
                         : kind == RDLNumberFormatKindPercent  ? kRDLDefaultPercentDecimalDigits
                                                               : kRDLDefaultNumberDecimalDigits;
    RDLFormatDigits *d = RDLDigitsOfNumber(n, significant);
    if (kind == RDLNumberFormatKindPercent && [d.figures length])
      d.point += kRDLPercentScalePlaces;
    d = RDLDigitsRounded(d, d.point + decimals);
    NSString *figures = RDLFixedFigures(d, decimals, kind != RDLNumberFormatKindFixed, c);
    if (kind == RDLNumberFormatKindCurrency)
      return RDLInPattern(d.negative ? c.currencyNegativePattern : c.currencyPattern, figures, d.negative, c);
    if (kind == RDLNumberFormatKindPercent)
      return RDLInPattern(d.negative ? c.percentNegativePattern : c.percentPattern, figures, d.negative, c);
    return RDLSigned(figures, d.negative, c);
  }
  }
}

// The most digits an exponent in a custom format is padded to, as .NET has it.
static const NSInteger kRDLCustomExponentDigitsLimit = 10;

// Where section `section` -- 0, 1 or 2 -- of a custom number format starts, as
// .NET finds it: past quoted text and escapes, and at the first section when
// the format has not that many or the one asked for is empty.
static NSUInteger RDLFormatSection(const unichar *f, NSUInteger length, NSInteger section) {
  if (section == 0)
    return 0;
  NSUInteger src = 0;
  while (src < length) {
    unichar ch = f[src++];
    if (ch == '\'' || ch == '"') {
      while (src < length && f[src++] != ch) {
      }
    } else if (ch == '\\') {
      if (src < length)
        src += 1;
    } else if (ch == ';') {
      if (--section != 0)
        continue;
      return src < length && f[src] != ';' ? src : 0;
    }
  }
  return 0;
}

// A number in a custom format, as .NET Framework's NumberToStringFormat writes
// it: up to three sections, for positive, negative and zero, the negative one
// writing no sign of its own; 0 and # placeholders, the digits laid out from
// the decimal point, so literal text between placeholders stays where it is
// ("(###) ###-####"); a comma between placeholders groups and one just before
// the point divides by a thousand; % and ‰ scale; E+0 and the like make it
// scientific; quoted and escaped text is copied. A number that rounds to zero
// takes the zero section.
NSString *RDLCustomNumberText(RDLNumber *n, NSString *format, RDLNumberCulture *c) {
  RDLNumericType type = [n type];
  if ([n isFloatingPoint] && !isfinite([n doubleValue]))
    return [n description];
  NSUInteger length = [format length];
  NSMutableData *buffer = [NSMutableData dataWithLength:(length + 1) * sizeof(unichar)];
  unichar *f = (unichar *)[buffer mutableBytes];
  [format getCharacters:f range:NSMakeRange(0, length)];
  RDLFormatDigits *number = RDLDigitsOfNumber(n, type == RDLNumericTypeSingle ? kRDLSingleSignificantDigits
                                                                              : kRDLDoubleSignificantDigits);
  NSUInteger section = RDLFormatSection(f, length, [number.figures length] == 0 ? 2 : number.negative ? 1 : 0);
  NSInteger digitCount, decimalPos, firstDigit, lastDigit, thousandPos, thousandCount, scaleAdjust;
  BOOL scientific, thousandSeps;
  for (;;) {
    digitCount = 0;
    decimalPos = -1;
    firstDigit = NSIntegerMax;
    lastDigit = 0;
    scientific = NO;
    thousandPos = -1;
    thousandCount = 0;
    thousandSeps = NO;
    scaleAdjust = 0;
    NSUInteger src = section;
    while (src < length) {
      unichar ch = f[src++];
      if (ch == ';')
        break;
      switch (ch) {
      case '#':
        digitCount += 1;
        break;
      case '0':
        if (firstDigit == NSIntegerMax)
          firstDigit = digitCount;
        digitCount += 1;
        lastDigit = digitCount;
        break;
      case '.':
        if (decimalPos < 0)
          decimalPos = digitCount;
        break;
      case ',':
        if (digitCount > 0 && decimalPos < 0) {
          if (thousandPos >= 0) {
            if (thousandPos == digitCount) {
              thousandCount += 1;
              break;
            }
            thousandSeps = YES;
          }
          thousandPos = digitCount;
          thousandCount = 1;
        }
        break;
      case '%':
        scaleAdjust += 2;
        break;
      case 0x2030:
        scaleAdjust += 3;
        break;
      case '\'':
      case '"':
        while (src < length && f[src++] != ch) {
        }
        break;
      case '\\':
        if (src < length)
          src += 1;
        break;
      case 'E':
      case 'e':
        if (src < length &&
            (f[src] == '0' || ((f[src] == '+' || f[src] == '-') && src + 1 < length && f[src + 1] == '0'))) {
          while (++src < length && f[src] == '0') {
          }
          scientific = YES;
        }
        break;
      default:
        break;
      }
    }
    if (decimalPos < 0)
      decimalPos = digitCount;
    if (thousandPos >= 0) {
      if (thousandPos == decimalPos)
        scaleAdjust -= thousandCount * 3;
      else
        thousandSeps = YES;
    }
    if ([number.figures length]) {
      number.point += scaleAdjust;
      number = RDLDigitsRounded(number, scientific ? digitCount : number.point + digitCount - decimalPos);
      if ([number.figures length] == 0) {
        NSUInteger zero = RDLFormatSection(f, length, 2);
        if (zero != section) {
          section = zero;
          continue;
        }
      }
    } else {
      number.negative = NO;
      number.point = 0;
    }
    break;
  }
  NSString *figures = number.figures;
  firstDigit = firstDigit < decimalPos ? decimalPos - firstDigit : 0;
  lastDigit = lastDigit > decimalPos ? decimalPos - lastDigit : 0;
  NSInteger digPos = scientific ? decimalPos : MAX(number.point, decimalPos);
  NSInteger adjust = scientific ? 0 : number.point - decimalPos;
  // Where group separators go, counted in digits from the decimal point.
  NSMutableArray<NSNumber *> *separators = [NSMutableArray array];
  if (thousandSeps && [c.groupSeparator length]) {
    NSInteger size = c.groupSize, total = c.groupSize;
    NSInteger digits = MAX(firstDigit, digPos + (adjust < 0 ? adjust : 0));
    while (size > 0 && digits > total) {
      [separators addObject:@(total)];
      if (c.secondaryGroupSize > 0)
        size = c.secondaryGroupSize;
      total += size;
    }
  }
  NSInteger separator = (NSInteger)[separators count] - 1;
  NSUInteger next = 0;
  NSMutableString *out = [NSMutableString string];
  if (number.negative && section == 0)
    [out appendString:c.minusSign];
  BOOL decimalWritten = NO;
  NSUInteger src = section;
  while (src < length) {
    unichar ch = f[src++];
    if (ch == ';')
      break;
    if (adjust > 0 && (ch == '#' || ch == '0' || ch == '.')) {
      // More whole digits than placeholders: the rest go before the first.
      while (adjust > 0) {
        unichar digit = next < [figures length] ? [figures characterAtIndex:next++] : '0';
        [out appendFormat:@"%C", digit];
        if (thousandSeps && digPos > 1 && separator >= 0 && digPos == [separators[(NSUInteger)separator] integerValue] + 1) {
          [out appendString:c.groupSeparator];
          separator -= 1;
        }
        digPos -= 1;
        adjust -= 1;
      }
    }
    switch (ch) {
    case '#':
    case '0': {
      unichar digit = 0;
      if (adjust < 0) {
        adjust += 1;
        digit = digPos <= firstDigit ? '0' : 0;
      } else {
        digit = next < [figures length] ? [figures characterAtIndex:next++] : (digPos > lastDigit ? '0' : 0);
      }
      if (digit) {
        [out appendFormat:@"%C", digit];
        if (thousandSeps && digPos > 1 && separator >= 0 && digPos == [separators[(NSUInteger)separator] integerValue] + 1) {
          [out appendString:c.groupSeparator];
          separator -= 1;
        }
      }
      digPos -= 1;
      break;
    }
    case '.':
      if (digPos != 0 || decimalWritten)
        break;
      if (lastDigit < 0 || (decimalPos < digitCount && next < [figures length])) {
        [out appendString:c.decimalSeparator];
        decimalWritten = YES;
      }
      break;
    case 0x2030:
      [out appendString:c.perMilleSymbol];
      break;
    case '%':
      [out appendString:c.percentSymbol];
      break;
    case ',':
      break;
    case '\'':
    case '"':
      while (src < length) {
        unichar quoted = f[src++];
        if (quoted == ch)
          break;
        [out appendFormat:@"%C", quoted];
      }
      break;
    case '\\':
      if (src < length)
        [out appendFormat:@"%C", f[src++]];
      break;
    case 'E':
    case 'e': {
      if (!scientific) {
        [out appendFormat:@"%C", ch];
        if (src < length && (f[src] == '+' || f[src] == '-'))
          [out appendFormat:@"%C", f[src++]];
        while (src < length && f[src] == '0')
          [out appendFormat:@"%C", f[src++]];
        break;
      }
      BOOL positiveSign = NO;
      NSInteger zeros = 0;
      if (src < length && f[src] == '0') {
        zeros += 1;
      } else if (src + 1 < length && f[src] == '+' && f[src + 1] == '0') {
        positiveSign = YES;
      } else if (!(src + 1 < length && f[src] == '-' && f[src + 1] == '0')) {
        [out appendFormat:@"%C", ch];
        break;
      }
      while (++src < length && f[src] == '0')
        zeros += 1;
      zeros = MIN(zeros, kRDLCustomExponentDigitsLimit);
      NSInteger exponent = [figures length] ? number.point - decimalPos : 0;
      NSString *digits = [NSString stringWithFormat:@"%ld", labs((long)exponent)];
      [out appendFormat:@"%C%@%@%@", ch, exponent < 0 ? c.minusSign : positiveSign ? c.plusSign : @"",
                        RDLZeros(zeros - (NSInteger)[digits length]), digits];
      scientific = NO;
      break;
    }
    default:
      [out appendFormat:@"%C", ch];
      break;
    }
  }
  return out;
}
