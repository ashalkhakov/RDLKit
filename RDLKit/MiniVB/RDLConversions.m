/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// VB's conversions and the arithmetic the math functions share: rounding as .NET rounds, whole parts, signs.
#import "RDLRuntimeLibrary.h"

RDLConversionTarget RDLConversionTargetNamed(NSString *name, RDLConversionStyle *style) {
  static NSDictionary<NSString *, NSNumber *> *visualBasic = nil, *dotNet = nil;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    visualBasic = @{
      @"cbyte" : @(RDLConversionTargetByte), @"csbyte" : @(RDLConversionTargetSByte),
      @"cshort" : @(RDLConversionTargetShort), @"cushort" : @(RDLConversionTargetUShort),
      @"cint" : @(RDLConversionTargetInteger), @"cuint" : @(RDLConversionTargetUInteger),
      @"clng" : @(RDLConversionTargetLong), @"culng" : @(RDLConversionTargetULong),
      @"csng" : @(RDLConversionTargetSingle), @"cdbl" : @(RDLConversionTargetDouble),
      @"cdec" : @(RDLConversionTargetDecimal)
    };
    dotNet = @{
      @"convert.tobyte" : @(RDLConversionTargetByte), @"convert.tosbyte" : @(RDLConversionTargetSByte),
      @"convert.toint16" : @(RDLConversionTargetShort), @"convert.touint16" : @(RDLConversionTargetUShort),
      @"convert.toint32" : @(RDLConversionTargetInteger), @"convert.touint32" : @(RDLConversionTargetUInteger),
      @"convert.toint64" : @(RDLConversionTargetLong), @"convert.touint64" : @(RDLConversionTargetULong),
      @"convert.tosingle" : @(RDLConversionTargetSingle), @"convert.todouble" : @(RDLConversionTargetDouble),
      @"convert.todecimal" : @(RDLConversionTargetDecimal)
    };
  });
  NSNumber *found = visualBasic[name];
  *style = RDLConversionStyleVisualBasic;
  if (found == nil) {
    found = dotNet[name];
    *style = RDLConversionStyleDotNet;
  }
  return found ? (RDLConversionTarget)[found integerValue] : RDLConversionTargetUnspecified;
}

static NSString *RDLConversionTargetName(RDLConversionTarget target) {
  switch (target) {
  case RDLConversionTargetByte:
    return @"Byte";
  case RDLConversionTargetSByte:
    return @"SByte";
  case RDLConversionTargetShort:
    return @"Short";
  case RDLConversionTargetUShort:
    return @"UShort";
  case RDLConversionTargetInteger:
    return @"Integer";
  case RDLConversionTargetUInteger:
    return @"UInteger";
  case RDLConversionTargetULong:
    return @"ULong";
  case RDLConversionTargetSingle:
    return @"Single";
  case RDLConversionTargetDouble:
    return @"Double";
  case RDLConversionTargetDecimal:
    return @"Decimal";
  default:
    return @"Long";
  }
}

// VB takes True as the largest value of these rather than -1.
static BOOL RDLIsUnsignedTarget(RDLConversionTarget target) {
  return target == RDLConversionTargetByte || target == RDLConversionTargetUShort ||
         target == RDLConversionTargetUInteger || target == RDLConversionTargetULong;
}

static BOOL RDLIsWholeTarget(RDLConversionTarget target) {
  return target != RDLConversionTargetSingle && target != RDLConversionTargetDouble &&
         target != RDLConversionTargetDecimal;
}

static RDLExprError *RDLInvalidConversion(id v, NSString *typeName) {
  return [RDLExprError
      errorWithMessage:[NSString stringWithFormat:@"Conversion from '%@' to type '%@' is not valid.", RDLStr(v), typeName]];
}

// Or the error VB or .NET throws for a date or text that writes no number.
static id RDLConversionOperand(id v, RDLConversionTarget target, RDLConversionStyle style, NSString *typeName) {
  if (RDLIsError(v))
    return v;
  BOOL whole = RDLIsWholeTarget(target);
  if (RDLNumberIsBoolean(v)) {
    if (![v boolValue])
      return RDLInt(0);
    if (style == RDLConversionStyleDotNet)
      return RDLInt(1);
    return RDLIsUnsignedTarget(target) ? [RDLNumber largestValueOfConversionTarget:target] : RDLShort(-1);
  }
  if (RDLIsNothing(v))
    return RDLInt(0);
  RDLNumber *number = [RDLNumber numberFromValue:v];
  if (number)
    return number;
  if (![v isKindOfClass:[NSString class]])
    return RDLInvalidConversion(v, typeName);
  NSString *text = [(NSString *)v stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (style == RDLConversionStyleDotNet && whole) {
    NSScanner *scanner = [NSScanner scannerWithString:text];
    [scanner scanString:@"-" intoString:NULL] || [scanner scanString:@"+" intoString:NULL];
    NSString *figures = nil;
    BOOL wholeNumber = [scanner scanCharactersFromSet:[NSCharacterSet decimalDigitCharacterSet] intoString:&figures] &&
                       [scanner isAtEnd];
    RDLNumber *d = wholeNumber ? [RDLNumber decimalWithText:text] : nil;
    return d ?: [RDLExprError errorWithMessage:@"Input string was not in a correct format."];
  }
  if (!RDLNumericLike(text))
    return RDLInvalidConversion(v, typeName);
  if (target == RDLConversionTargetDecimal) {
    NSString *bare = [[text stringByReplacingOccurrencesOfString:@"," withString:@""]
        stringByReplacingOccurrencesOfString:@"$"
                                  withString:@""];
    RDLNumber *d = [RDLNumber decimalWithText:bare];
    if (d)
      return d;
  }
  return RDLDouble(RDLNum(text));
}

// Convert.ToBoolean reads only "True" and "False" from text.
id RDLConvertToBoolean(id value, RDLConversionStyle style) {
  if (style == RDLConversionStyleDotNet && [value isKindOfClass:[NSString class]] && !RDLIsNothing(value)) {
    NSString *text = [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([text caseInsensitiveCompare:@"True"] != NSOrderedSame && [text caseInsensitiveCompare:@"False"] != NSOrderedSame)
      return [RDLExprError errorWithMessage:@"String was not recognized as a valid Boolean."];
  }
  return RDLBooleanOperand(value);
}

id RDLValueConvertedToBoolean(id value) {
  return RDLConvertToBoolean(value, RDLConversionStyleVisualBasic);
}

BOOL RDLTextMatchesLikePattern(NSString *text, NSString *pattern, BOOL ignoringCase) {
  return RDLLike(text, pattern, ignoringCase, NULL);
}

// Whole types round to even; the error VB throws where it does not fit.
id RDLConvert(id value, RDLConversionTarget target, RDLConversionStyle style) {
  id n = RDLConversionOperand(value, target, style, RDLConversionTargetName(target));
  if (RDLIsError(n))
    return n;
  RDLNumberFailure failure = RDLNumberFailureUnspecified;
  return [(RDLNumber *)n numberConvertedTo:target failure:&failure] ?: RDLNumberError(failure);
}

id RDLValueConvertedTo(id value, RDLConversionTarget target) {
  return RDLConvert(value, target, RDLConversionStyleVisualBasic);
}

static NSDate *RDLReadDateFromText(NSString *text);

// nil when not a date. Cached per thread and time zone (up to kRDLKeptPerThread): reading tries several ICU patterns in turn.
NSDate *RDLDateFromText(NSString *text) {
  if (text == nil)
    return nil;
  NSMutableDictionary *thread = [[NSThread currentThread] threadDictionary];
  NSCache<NSString *, id> *kept = thread[@"RDLDatesFromText"];
  NSString *zone = [[NSTimeZone defaultTimeZone] name];
  if (kept == nil || ![thread[@"RDLDatesFromTextZone"] isEqual:zone]) {
    kept = [[NSCache alloc] init];
    kept.countLimit = kRDLKeptPerThread;
    thread[@"RDLDatesFromText"] = kept;
    thread[@"RDLDatesFromTextZone"] = zone;
  }
  NSString *key = [text copy];
  id d = [kept objectForKey:key];
  if (d == nil) {
    d = RDLReadDateFromText(key) ?: [NSNull null];
    [kept setObject:d forKey:key];
  }
  return d == [NSNull null] ? nil : d;
}

static NSDate *RDLReadDateFromText(NSString *text) {
  // RDLDateLiteral first: on GNUstep RDLAsDate's date-only patterns would swallow M/d/yyyy with a time and drop the time.
  NSDate *d = RDLDateLiteral(text) ?: RDLAsDate(text, nil);
  if (d)
    return d;
  NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  // Formats with a time first: GNUstep's NSDateFormatter lets a date-only pattern swallow a string with a time.
  for (NSString *format in @[
         @"MMMM d, yyyy h:mm a", @"yyyy-MM-dd'T'HH:mm:ssZZZZZ", @"yyyy-MM-dd'T'HH:mm:ss.SSS",
         @"yyyy-MM-dd'T'HH:mm:ss.SSSZZZZZ", @"MMMM d, yyyy", @"d MMMM yyyy", @"EEEE, MMMM d, yyyy"
       ]) {
    if ((d = RDLDateInPOSIXPattern(trimmed, format, RDLDateReadingBehavior10_4)))
      return d;
  }
  return nil;
}

// Nothing is 1 January 0001; a number is this kit's milliseconds since 1970; anything else is VB's error.
id RDLConvertToDate(id v) {
  if (RDLIsError(v) || [v isKindOfClass:[NSDate class]])
    return v;
  if (RDLIsNothing(v)) {
    NSDateComponents *first = [[NSDateComponents alloc] init];
    first.year = 1;
    first.month = 1;
    first.day = 1;
    return [[NSCalendar currentCalendar] dateFromComponents:first];
  }
  if ([RDLNumber numberFromValue:v])
    return RDLAsDate(v, nil);
  NSDate *d = [v isKindOfClass:[NSString class]] ? RDLDateFromText(v) : nil;
  return d ?: RDLInvalidConversion(v, @"Date");
}

// In the number's own type; Int goes down, Fix toward zero; text reads as a Double.
id RDLWholePart(id v, BOOL towardZero) {
  id n = RDLNumericOperand(v);
  return RDLIsError(n) ? n : [(RDLNumber *)n wholePartTowardZero:towardZero];
}

// The smallest whole number of a type has no absolute value in it.
id RDLAbsolute(id v) {
  id n = RDLNumericOperand(v);
  if (RDLIsError(n))
    return n;
  RDLNumberFailure failure = RDLNumberFailureUnspecified;
  return [(RDLNumber *)n absoluteValueWithFailure:&failure] ?: RDLNumberError(failure);
}

id RDLDoubleOperand(id v) {
  id n = RDLNumericOperand(v);
  return RDLIsError(n) ? n : RDLDouble([(RDLNumber *)n doubleValue]);
}

// With .NET's answers where the logarithm has none.
double RDLLogarithm(double a, double base) {
  if (isnan(a))
    return a;
  if (isnan(base) || base == 1 || (a != 1 && (base == 0 || (isinf(base) && base > 0))))
    return NAN;
  return log(a) / log(base);
}

@implementation RDLMidpointRoundingValue

+ (instancetype)valueWithMode:(RDLMidpointRounding)mode {
  RDLMidpointRoundingValue *value = [[self alloc] init];
  value->_mode = mode;
  return value;
}

// As .NET writes an enumeration's value: by its name.
- (NSString *)description {
  return _mode == RDLMidpointRoundingAwayFromZero ? @"AwayFromZero" : @"ToEven";
}

@end

// As .NET's overloads: whole numbers and Decimals round as Decimal, others as Double; halves to even unless AwayFromZero; refused digits are #Error.
id RDLRound(id value, id second, id third) {
  id n = RDLNumericOperand(value);
  if (RDLIsError(n))
    return n;
  RDLMidpointRounding mode = RDLMidpointRoundingToEven;
  id digitsGiven = second;
  if ([second isKindOfClass:[RDLMidpointRoundingValue class]]) {
    mode = [(RDLMidpointRoundingValue *)second mode];
    digitsGiven = nil;
  } else if ([third isKindOfClass:[RDLMidpointRoundingValue class]]) {
    mode = [(RDLMidpointRoundingValue *)third mode];
  }
  NSInteger digits = 0;
  if (!RDLIsNothing(digitsGiven)) {
    id d = RDLValueConvertedTo(digitsGiven, RDLConversionTargetInteger);
    if (RDLIsError(d))
      return d;
    digits = (NSInteger)[(RDLNumber *)d longLongValue];
  }
  RDLNumberFailure failure = RDLNumberFailureUnspecified;
  return [(RDLNumber *)n numberRoundedToDigits:digits midpoint:mode failure:&failure] ?: RDLNumberError(failure);
}

// A whole number or a Decimal gives a Decimal, anything else a Double, as .NET's overloads have it.
id RDLMathWhole(id value, RDLWholeRounding rounding) {
  id n = RDLNumericOperand(value);
  return RDLIsError(n) ? n : [(RDLNumber *)n numberByRounding:rounding];
}

// .NET refuses NaN.
id RDLSign(id value) {
  id n = RDLNumericOperand(value);
  if (RDLIsError(n))
    return n;
  RDLNumberFailure failure = RDLNumberFailureUnspecified;
  return [(RDLNumber *)n signWithFailure:&failure] ?: RDLNumberError(failure);
}

// In the wider of the two types, exactly for whole numbers and Decimals, as .NET's overloads have it; NaN if either is.
id RDLExtreme(id left, id right, BOOL largest) {
  id a = RDLNumericOperand(left), b = RDLNumericOperand(right);
  if (RDLIsError(a))
    return a;
  if (RDLIsError(b))
    return b;
  return [RDLNumber extremeOf:a and:b largest:largest];
}

id RDLOfTwoDoubles(id left, id right, double (*function)(double, double)) {
  id x = RDLDoubleOperand(left), y = RDLDoubleOperand(right);
  if (RDLIsError(x))
    return x;
  if (RDLIsError(y))
    return y;
  return RDLDouble(function([(RDLNumber *)x doubleValue], [(RDLNumber *)y doubleValue]));
}

// None for a field not declared a number.
RDLConversionTarget RDLConversionTargetOfFieldType(RDLFieldDataType type, RDLNumericType *carried) {
  switch (type) {
  case RDLFieldDataTypeShort:
    *carried = RDLNumericTypeShort;
    return RDLConversionTargetShort;
  case RDLFieldDataTypeInteger:
    *carried = RDLNumericTypeInteger;
    return RDLConversionTargetInteger;
  case RDLFieldDataTypeLong:
    *carried = RDLNumericTypeLong;
    return RDLConversionTargetLong;
  case RDLFieldDataTypeSingle:
    *carried = RDLNumericTypeSingle;
    return RDLConversionTargetSingle;
  case RDLFieldDataTypeFloat:
    *carried = RDLNumericTypeDouble;
    return RDLConversionTargetDouble;
  case RDLFieldDataTypeDecimal:
    *carried = RDLNumericTypeDecimal;
    return RDLConversionTargetDecimal;
  default:
    *carried = RDLNumericTypeUnspecified;
    return RDLConversionTargetUnspecified;
  }
}
