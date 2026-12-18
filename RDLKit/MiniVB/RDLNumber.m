#import "RDLNumber.h"
#import "RDLExpression.h"
#import "RDLKeptCulture.h"
#import <math.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import "RDLNumberInternal.h"

#pragma mark - RDLNumber

// The arithmetic operators, for the one method that does them all.
typedef NS_ENUM(NSInteger, RDLArithmetic) {
  RDLArithmeticUnspecified = 0,
  RDLArithmeticAdd,
  RDLArithmeticSubtract,
  RDLArithmeticMultiply,
  RDLArithmeticDivide,
  RDLArithmeticIntegerDivide,
  RDLArithmeticModulo,
};

typedef NS_ENUM(NSInteger, RDLBitwise) {
  RDLBitwiseUnspecified = 0,
  RDLBitwiseAnd,
  RDLBitwiseOr,
  RDLBitwiseXor,
  RDLBitwiseNot,
};

static BOOL RDLIsWholeType(RDLNumericType type) {
  return type == RDLNumericTypeShort || type == RDLNumericTypeInteger || type == RDLNumericTypeLong;
}

@implementation RDLNumber {
  RDLNumericType _type;
  int64_t _whole;       // Short, Integer, Long
  double _floating;     // Single, Double
  RDLDecimal _decimal;  // Decimal
}

#pragma mark Making one

+ (instancetype)numberWithType:(RDLNumericType)type {
  RDLNumber *n = [[self alloc] init];
  n->_type = type;
  return n;
}

+ (instancetype)numberWithShort:(int16_t)value {
  RDLNumber *n = [self numberWithType:RDLNumericTypeShort];
  n->_whole = value;
  return n;
}

+ (instancetype)numberWithInteger:(int32_t)value {
  RDLNumber *n = [self numberWithType:RDLNumericTypeInteger];
  n->_whole = value;
  return n;
}

+ (instancetype)numberWithLong:(int64_t)value {
  RDLNumber *n = [self numberWithType:RDLNumericTypeLong];
  n->_whole = value;
  return n;
}

+ (instancetype)numberWithSingle:(float)value {
  RDLNumber *n = [self numberWithType:RDLNumericTypeSingle];
  n->_floating = value;
  return n;
}

+ (instancetype)numberWithDouble:(double)value {
  RDLNumber *n = [self numberWithType:RDLNumericTypeDouble];
  n->_floating = value;
  return n;
}

+ (instancetype)numberWithDecimal:(RDLDecimal)value {
  RDLNumber *n = [self numberWithType:RDLNumericTypeDecimal];
  n->_decimal = value;
  return n;
}

+ (instancetype)decimalWithLong:(int64_t)value {
  return [self numberWithDecimal:RDLDecimalWithLong(value)];
}

+ (instancetype)decimalWithUnsignedLong:(uint64_t)value {
  return [self numberWithDecimal:RDLDecimalWithMagnitude(value, NO)];
}

+ (instancetype)numberWithWhole:(int64_t)value type:(RDLNumericType)type {
  switch (type) {
  case RDLNumericTypeShort:
    return value < INT16_MIN || value > INT16_MAX ? nil : [self numberWithShort:(int16_t)value];
  case RDLNumericTypeInteger:
    return value < INT32_MIN || value > INT32_MAX ? nil : [self numberWithInteger:(int32_t)value];
  case RDLNumericTypeLong:
    return [self numberWithLong:value];
  case RDLNumericTypeDecimal:
    return [self decimalWithLong:value];
  default:
    return nil;
  }
}

+ (instancetype)decimalWithText:(NSString *)text {
  RDLDecimal d;
  if (text == nil || RDLDecimalFromText(text, &d) != RDLDecimalParseNumber)
    return nil;
  return [self numberWithDecimal:d];
}

+ (instancetype)doubleWithText:(NSString *)text {
  NSString *s = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([s length] == 0)
    return nil;
  s = [[s stringByReplacingOccurrencesOfString:@"," withString:@""] stringByReplacingOccurrencesOfString:@"$"
                                                                                             withString:@""];
  NSScanner *scanner = [NSScanner scannerWithString:s];
  double d = 0;
  if (![scanner scanDouble:&d] || ![scanner isAtEnd])
    return nil;
  return [self numberWithDouble:d];
}

+ (instancetype)numberWithFoundationNumber:(NSNumber *)number {
  if (![number isKindOfClass:[NSNumber class]] || RDLNumberIsBoolean(number))
    return nil;
  if ([number isKindOfClass:[NSDecimalNumber class]])
    return [self decimalWithText:[number description]];
  const char *encoding = [number objCType];
  switch (encoding ? encoding[0] : 'd') {
  case 'c':
  case 'C':
  case 's':
    return [self numberWithShort:[number shortValue]];
  case 'S':
  case 'i':
    return [self numberWithInteger:[number intValue]];
  case 'I':
  case 'l':
  case 'L':
  case 'q':
    return [self numberWithLong:[number longLongValue]];
  case 'Q':
    return [number unsignedLongLongValue] > INT64_MAX ? [self decimalWithUnsignedLong:[number unsignedLongLongValue]]
                                                      : [self numberWithLong:[number longLongValue]];
  case 'f':
    return [self numberWithSingle:[number floatValue]];
  default:
    return [self numberWithDouble:[number doubleValue]];
  }
}

+ (instancetype)numberFromValue:(id)value {
  if ([value isKindOfClass:[RDLNumber class]])
    return value;
  return [value isKindOfClass:[NSNumber class]] ? [self numberWithFoundationNumber:value] : nil;
}

- (id)copyWithZone:(NSZone *)zone {
  return self;
}

#pragma mark What it is

- (RDLNumericType)type {
  return _type;
}

- (BOOL)isWhole {
  return RDLIsWholeType(_type);
}

- (BOOL)isFloatingPoint {
  return _type == RDLNumericTypeSingle || _type == RDLNumericTypeDouble;
}

- (BOOL)isNaN {
  return [self isFloatingPoint] && isnan(_floating);
}

- (BOOL)isZero {
  if ([self isWhole])
    return _whole == 0;
  if (_type == RDLNumericTypeDecimal)
    return _decimal.mantissa == 0;
  return _floating == 0;
}

- (BOOL)isNegative {
  if ([self isWhole])
    return _whole < 0;
  if (_type == RDLNumericTypeDecimal)
    return _decimal.negative && _decimal.mantissa != 0;
  return _floating < 0;
}

- (double)doubleValue {
  if ([self isWhole])
    return (double)_whole;
  if (_type == RDLNumericTypeDecimal)
    return RDLDecimalDouble(_decimal);
  return _floating;
}

- (float)floatValue {
  return (float)[self doubleValue];
}

- (long long)longLongValue {
  if ([self isWhole])
    return _whole;
  if (_type == RDLNumericTypeDecimal) {
    RDLDecimal whole = RDLDecimalRounded(_decimal, 0, RDLDropRoundingTowardZero);
    if (whole.mantissa > (RDLUInt128)INT64_MAX)
      return whole.negative ? INT64_MIN : INT64_MAX;
    return whole.negative ? -(int64_t)whole.mantissa : (int64_t)whole.mantissa;
  }
  double d = trunc(_floating);
  if (isnan(d))
    return 0;
  if (d >= (double)INT64_MAX)
    return INT64_MAX;
  return d <= (double)INT64_MIN ? INT64_MIN : (int64_t)d;
}

- (NSInteger)integerValue {
  long long whole = [self longLongValue];
  return whole > NSIntegerMax ? NSIntegerMax : whole < NSIntegerMin ? NSIntegerMin : (NSInteger)whole;
}

- (NSUInteger)scale {
  return _type == RDLNumericTypeDecimal ? _decimal.scale : 0;
}

- (NSNumber *)foundationNumber {
  switch (_type) {
  case RDLNumericTypeShort:
    return [NSNumber numberWithShort:(short)_whole];
  case RDLNumericTypeInteger:
    return [NSNumber numberWithInt:(int)_whole];
  case RDLNumericTypeLong:
    return [NSNumber numberWithLongLong:_whole];
  case RDLNumericTypeSingle:
    return [NSNumber numberWithFloat:(float)_floating];
  case RDLNumericTypeDecimal:
    return [NSDecimalNumber decimalNumberWithString:RDLDecimalText(_decimal)
                                             locale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
  default:
    return [NSNumber numberWithDouble:_floating];
  }
}

// The value as a Decimal, for a whole number or a Decimal.
- (RDLDecimal)exactDecimal {
  return _type == RDLNumericTypeDecimal ? _decimal : RDLDecimalWithLong(_whole);
}

// A number as \ and the bitwise operators take one: a whole number as it is,
// anything else rounded to even into a Long.
- (RDLNumber *)wholeOperandWithFailure:(RDLNumberFailure *)failure {
  if ([self isWhole])
    return self;
  if (_type == RDLNumericTypeDecimal) {
    RDLDecimal whole = RDLDecimalRounded(_decimal, 0, RDLDropRoundingToEven);
    RDLUInt128 largest = whole.negative ? (RDLUInt128)INT64_MAX + 1 : (RDLUInt128)INT64_MAX;
    if (whole.mantissa > largest) {
      RDLFail(failure, RDLNumberFailureOverflow);
      return nil;
    }
    int64_t value = whole.negative ? (int64_t)(0 - (uint64_t)whole.mantissa) : (int64_t)whole.mantissa;
    return [RDLNumber numberWithLong:value];
  }
  double d = rint(_floating);
  // One past the largest Long is the power of two it rounds to as a Double.
  if (!(d >= (double)INT64_MIN && d < -(double)INT64_MIN)) {
    RDLFail(failure, RDLNumberFailureOverflow);
    return nil;
  }
  return [RDLNumber numberWithLong:(int64_t)d];
}

#pragma mark VB's operators

- (RDLNumber *)arithmetic:(RDLArithmetic)operation with:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  RDLNumber *a = self, *b = other;
  if (operation == RDLArithmeticIntegerDivide) {
    a = [a wholeOperandWithFailure:failure];
    b = a ? [b wholeOperandWithFailure:failure] : nil;
    if (a == nil || b == nil)
      return nil;
  }
  RDLNumericType type = MAX(a->_type, b->_type);
  if (operation == RDLArithmeticDivide && RDLIsWholeType(type))
    type = RDLNumericTypeDouble;
  if (RDLIsWholeType(type)) {
    int64_t x = a->_whole, y = b->_whole, r = 0;
    BOOL overflow = NO;
    switch (operation) {
    case RDLArithmeticAdd:
      overflow = __builtin_add_overflow(x, y, &r);
      break;
    case RDLArithmeticSubtract:
      overflow = __builtin_sub_overflow(x, y, &r);
      break;
    case RDLArithmeticMultiply:
      overflow = __builtin_mul_overflow(x, y, &r);
      break;
    case RDLArithmeticIntegerDivide:
      if (y == 0) {
        RDLFail(failure, RDLNumberFailureDivisionByZero);
        return nil;
      }
      overflow = x == INT64_MIN && y == -1;
      r = overflow ? 0 : x / y;
      break;
    case RDLArithmeticModulo:
      if (y == 0) {
        RDLFail(failure, RDLNumberFailureDivisionByZero);
        return nil;
      }
      r = y == -1 ? 0 : x % y;
      break;
    default:
      return nil;
    }
    RDLNumber *result = overflow ? nil : [RDLNumber numberWithWhole:r type:type];
    if (result == nil)
      RDLFail(failure, RDLNumberFailureOverflow);
    return result;
  }
  if (type == RDLNumericTypeDecimal) {
    RDLDecimal x = [a exactDecimal], y = [b exactDecimal], r;
    RDLNumberFailure why = RDLNumberFailureUnspecified;
    switch (operation) {
    case RDLArithmeticAdd:
      why = RDLDecimalAdd(x, y, &r) ? RDLNumberFailureUnspecified : RDLNumberFailureOverflow;
      break;
    case RDLArithmeticSubtract:
      y.negative = !y.negative && y.mantissa != 0;
      why = RDLDecimalAdd(x, y, &r) ? RDLNumberFailureUnspecified : RDLNumberFailureOverflow;
      break;
    case RDLArithmeticMultiply:
      why = RDLDecimalMultiply(x, y, &r) ? RDLNumberFailureUnspecified : RDLNumberFailureOverflow;
      break;
    case RDLArithmeticDivide:
      why = RDLDecimalDivide(x, y, &r);
      break;
    case RDLArithmeticModulo:
      why = RDLDecimalModulo(x, y, &r);
      break;
    default:
      return nil;
    }
    if (why != RDLNumberFailureUnspecified) {
      RDLFail(failure, why);
      return nil;
    }
    return [RDLNumber numberWithDecimal:r];
  }
  double x = [a doubleValue], y = [b doubleValue], r = 0;
  switch (operation) {
  case RDLArithmeticAdd:
    r = x + y;
    break;
  case RDLArithmeticSubtract:
    r = x - y;
    break;
  case RDLArithmeticMultiply:
    r = x * y;
    break;
  case RDLArithmeticDivide:
    r = x / y;
    break;
  case RDLArithmeticModulo:
    r = fmod(x, y);
    break;
  default:
    return nil;
  }
  return type == RDLNumericTypeSingle ? [RDLNumber numberWithSingle:(float)r] : [RDLNumber numberWithDouble:r];
}

- (RDLNumber *)numberByAdding:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self arithmetic:RDLArithmeticAdd with:other failure:failure];
}

- (RDLNumber *)numberBySubtracting:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self arithmetic:RDLArithmeticSubtract with:other failure:failure];
}

- (RDLNumber *)numberByMultiplyingBy:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self arithmetic:RDLArithmeticMultiply with:other failure:failure];
}

- (RDLNumber *)numberByDividingBy:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self arithmetic:RDLArithmeticDivide with:other failure:failure];
}

- (RDLNumber *)numberByIntegerDividingBy:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self arithmetic:RDLArithmeticIntegerDivide with:other failure:failure];
}

- (RDLNumber *)numberByModulo:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self arithmetic:RDLArithmeticModulo with:other failure:failure];
}

- (RDLNumber *)numberByRaisingToPower:(RDLNumber *)other {
  return [RDLNumber numberWithDouble:pow([self doubleValue], [other doubleValue])];
}

- (RDLNumber *)negatedWithFailure:(RDLNumberFailure *)failure {
  if ([self isWhole]) {
    RDLNumber *r = _whole == INT64_MIN ? nil : [RDLNumber numberWithWhole:-_whole type:_type];
    if (r == nil)
      RDLFail(failure, RDLNumberFailureOverflow);
    return r;
  }
  if (_type == RDLNumericTypeDecimal) {
    RDLDecimal d = _decimal;
    d.negative = !d.negative && d.mantissa != 0;
    return [RDLNumber numberWithDecimal:d];
  }
  return _type == RDLNumericTypeSingle ? [RDLNumber numberWithSingle:-(float)_floating]
                                       : [RDLNumber numberWithDouble:-_floating];
}

- (RDLNumber *)absoluteValueWithFailure:(RDLNumberFailure *)failure {
  if ([self isWhole])
    return _whole < 0 ? [self negatedWithFailure:failure] : self;
  if (_type == RDLNumericTypeDecimal) {
    RDLDecimal d = _decimal;
    d.negative = NO;
    return [RDLNumber numberWithDecimal:d];
  }
  return _type == RDLNumericTypeSingle ? [RDLNumber numberWithSingle:fabsf((float)_floating)]
                                       : [RDLNumber numberWithDouble:fabs(_floating)];
}

- (RDLNumber *)bitwise:(RDLBitwise)operation with:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  RDLNumber *a = [self wholeOperandWithFailure:failure];
  RDLNumber *b = operation == RDLBitwiseNot ? a : [other wholeOperandWithFailure:failure];
  if (a == nil || b == nil)
    return nil;
  int64_t x = a->_whole, y = b->_whole;
  int64_t r = operation == RDLBitwiseNot ? ~x : operation == RDLBitwiseAnd ? (x & y) : operation == RDLBitwiseOr ? (x | y) : (x ^ y);
  RDLNumericType type = operation == RDLBitwiseNot ? a->_type : MAX(a->_type, b->_type);
  RDLNumber *result = [RDLNumber numberWithWhole:r type:type];
  if (result == nil)
    RDLFail(failure, RDLNumberFailureOverflow);
  return result;
}

- (RDLNumber *)numberByAnd:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self bitwise:RDLBitwiseAnd with:other failure:failure];
}

- (RDLNumber *)numberByOr:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self bitwise:RDLBitwiseOr with:other failure:failure];
}

- (RDLNumber *)numberByXor:(RDLNumber *)other failure:(RDLNumberFailure *)failure {
  return [self bitwise:RDLBitwiseXor with:other failure:failure];
}

- (RDLNumber *)bitwiseNotWithFailure:(RDLNumberFailure *)failure {
  return [self bitwise:RDLBitwiseNot with:nil failure:failure];
}

#pragma mark Comparing

- (BOOL)getComparison:(NSComparisonResult *)result withNumber:(RDLNumber *)other {
  RDLNumericType type = MAX(_type, other->_type);
  NSComparisonResult c = NSOrderedSame;
  if (RDLIsWholeType(type)) {
    c = _whole < other->_whole ? NSOrderedAscending : _whole > other->_whole ? NSOrderedDescending : NSOrderedSame;
  } else if (type == RDLNumericTypeDecimal) {
    c = RDLDecimalCompare([self exactDecimal], [other exactDecimal]);
  } else {
    double x = [self doubleValue], y = [other doubleValue];
    if (isnan(x) || isnan(y))
      return NO;
    c = x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
  }
  if (result)
    *result = c;
  return YES;
}

- (NSComparisonResult)compare:(RDLNumber *)other {
  NSComparisonResult c = NSOrderedSame;
  if ([self getComparison:&c withNumber:other])
    return c;
  BOOL mine = [self isNaN], theirs = [other isNaN];
  return mine && theirs ? NSOrderedSame : mine ? NSOrderedAscending : NSOrderedDescending;
}

- (BOOL)isEqualToNumber:(RDLNumber *)other {
  NSComparisonResult c = NSOrderedAscending;
  return other != nil && [self getComparison:&c withNumber:other] && c == NSOrderedSame;
}

- (BOOL)isEqual:(id)object {
  return object == self || ([object isKindOfClass:[RDLNumber class]] && [self isEqualToNumber:object]);
}

// Equal numbers of any type hash alike: a whole value by itself, anything
// else by its Double, the nearest any of them can say.
- (NSUInteger)hash {
  if ([self isWhole])
    return (NSUInteger)_whole;
  double d = [self doubleValue];
  if (d == 0)
    return 0;
  if (d == trunc(d) && d >= (double)INT64_MIN && d < -(double)INT64_MIN)
    return (NSUInteger)(int64_t)d;
  uint64_t bits = 0;
  memcpy(&bits, &d, sizeof bits);
  return (NSUInteger)(bits ^ (bits >> (kRDLLimbBits / 2)));
}

#pragma mark Converting

// A whole-number target's range and the type its result is carried in.
static void RDLWholeTargetRange(RDLConversionTarget target, int64_t *minimum, uint64_t *maximum,
                                RDLNumericType *carried) {
  switch (target) {
  case RDLConversionTargetByte:
    *minimum = 0, *maximum = UINT8_MAX, *carried = RDLNumericTypeShort;
    return;
  case RDLConversionTargetSByte:
    *minimum = INT8_MIN, *maximum = INT8_MAX, *carried = RDLNumericTypeShort;
    return;
  case RDLConversionTargetShort:
    *minimum = INT16_MIN, *maximum = INT16_MAX, *carried = RDLNumericTypeShort;
    return;
  case RDLConversionTargetUShort:
    *minimum = 0, *maximum = UINT16_MAX, *carried = RDLNumericTypeInteger;
    return;
  case RDLConversionTargetInteger:
    *minimum = INT32_MIN, *maximum = INT32_MAX, *carried = RDLNumericTypeInteger;
    return;
  case RDLConversionTargetUInteger:
    *minimum = 0, *maximum = UINT32_MAX, *carried = RDLNumericTypeLong;
    return;
  case RDLConversionTargetULong:
    *minimum = 0, *maximum = UINT64_MAX, *carried = RDLNumericTypeDecimal;
    return;
  default:
    *minimum = INT64_MIN, *maximum = INT64_MAX, *carried = RDLNumericTypeLong;
    return;
  }
}

- (RDLNumber *)numberConvertedTo:(RDLConversionTarget)target failure:(RDLNumberFailure *)failure {
  switch (target) {
  case RDLConversionTargetSingle:
    return [RDLNumber numberWithSingle:[self floatValue]];
  case RDLConversionTargetDouble:
    return [RDLNumber numberWithDouble:[self doubleValue]];
  case RDLConversionTargetDecimal: {
    if (_type == RDLNumericTypeDecimal || [self isWhole])
      return [RDLNumber numberWithDecimal:[self exactDecimal]];
    RDLDecimal d;
    RDLNumberFailure why = RDLDecimalFromDouble(_floating, _type == RDLNumericTypeSingle, &d);
    if (why != RDLNumberFailureUnspecified) {
      RDLFail(failure, why);
      return nil;
    }
    return [RDLNumber numberWithDecimal:d];
  }
  default:
    break;
  }
  int64_t minimum = 0;
  uint64_t maximum = 0;
  RDLNumericType carried = RDLNumericTypeUnspecified;
  RDLWholeTargetRange(target, &minimum, &maximum, &carried);
  RDLNumber *result = nil;
  if ([self isWhole]) {
    if (!(_whole < minimum || (_whole > 0 && (uint64_t)_whole > maximum)))
      result = carried == RDLNumericTypeDecimal ? [RDLNumber decimalWithLong:_whole]
                                                : [RDLNumber numberWithWhole:_whole type:carried];
  } else if (_type == RDLNumericTypeDecimal) {
    RDLDecimal whole = RDLDecimalRounded(_decimal, 0, RDLDropRoundingToEven);
    RDLUInt128 lowest = minimum < 0 ? (RDLUInt128)(-(minimum + 1)) + 1 : 0;
    BOOL fits = whole.negative ? whole.mantissa <= lowest : whole.mantissa <= (RDLUInt128)maximum;
    if (fits && carried == RDLNumericTypeDecimal)
      result = [RDLNumber numberWithDecimal:whole];
    else if (fits)
      result = [RDLNumber numberWithWhole:whole.negative ? (int64_t)(0 - (uint64_t)whole.mantissa)
                                                        : (int64_t)whole.mantissa
                                     type:carried];
  } else {
    double d = rint(_floating);
    // Every bound but the largest Long and ULong is exact as a Double, and one
    // past those is the power of two they round to.
    if (!(isnan(d) || d < (double)minimum || d >= (double)maximum + 1.0))
      result = carried == RDLNumericTypeDecimal ? [RDLNumber decimalWithUnsignedLong:(uint64_t)d]
                                                : [RDLNumber numberWithWhole:(int64_t)d type:carried];
  }
  if (result == nil)
    RDLFail(failure, RDLNumberFailureOverflow);
  return result;
}

+ (RDLNumber *)largestValueOfConversionTarget:(RDLConversionTarget)target {
  int64_t minimum = 0;
  uint64_t maximum = 0;
  RDLNumericType carried = RDLNumericTypeUnspecified;
  RDLWholeTargetRange(target, &minimum, &maximum, &carried);
  return [RDLNumber decimalWithUnsignedLong:maximum];
}

#pragma mark Maths

static double RDLDoubleWhole(double d, RDLWholeRounding rounding) {
  if (rounding == RDLWholeRoundingCeiling)
    return ceil(d);
  return rounding == RDLWholeRoundingTruncate ? trunc(d) : floor(d);
}

- (RDLNumber *)wholePartTowardZero:(BOOL)towardZero {
  if ([self isWhole])
    return self;
  RDLWholeRounding rounding = towardZero ? RDLWholeRoundingTruncate : RDLWholeRoundingFloor;
  if (_type == RDLNumericTypeDecimal)
    return [RDLNumber numberWithDecimal:RDLDecimalWhole(_decimal, rounding)];
  double d = RDLDoubleWhole(_floating, rounding);
  return _type == RDLNumericTypeSingle ? [RDLNumber numberWithSingle:(float)d] : [RDLNumber numberWithDouble:d];
}

- (RDLNumber *)numberByRounding:(RDLWholeRounding)rounding {
  if (_type == RDLNumericTypeDecimal || [self isWhole])
    return [RDLNumber numberWithDecimal:RDLDecimalWhole([self exactDecimal], rounding)];
  return [RDLNumber numberWithDouble:RDLDoubleWhole(_floating, rounding)];
}

- (RDLNumber *)numberRoundedToDigits:(NSInteger)digits
                            midpoint:(RDLMidpointRounding)midpoint
                             failure:(RDLNumberFailure *)failure {
  BOOL away = midpoint == RDLMidpointRoundingAwayFromZero;
  if (_type == RDLNumericTypeDecimal || [self isWhole]) {
    if (digits < 0 || digits > kRDLDecimalRoundingDigitsLimit) {
      RDLFail(failure, RDLNumberFailureDecimalRoundingDigits);
      return nil;
    }
    RDLDecimal d = RDLDecimalRounded([self exactDecimal], (unsigned)digits,
                                     away ? RDLDropRoundingAwayFromZero : RDLDropRoundingToEven);
    return [RDLNumber numberWithDecimal:d];
  }
  if (digits < 0 || digits > kRDLDoubleRoundingDigitsLimit) {
    RDLFail(failure, RDLNumberFailureDoubleRoundingDigits);
    return nil;
  }
  double d = _floating;
  if (fabs(d) < kRDLDoubleRoundingMagnitudeLimit) {
    double power = pow((double)kRDLTen, (double)digits);
    // rint follows the rounding mode, which is to even unless changed; round
    // takes a half away from zero.
    d = (away ? round(d * power) : rint(d * power)) / power;
  }
  return [RDLNumber numberWithDouble:d];
}

- (RDLNumber *)signWithFailure:(RDLNumberFailure *)failure {
  if ([self isNaN]) {
    RDLFail(failure, RDLNumberFailureNotANumber);
    return nil;
  }
  return [RDLNumber numberWithInteger:[self isZero] ? 0 : [self isNegative] ? -1 : 1];
}

+ (RDLNumber *)extremeOf:(RDLNumber *)first and:(RDLNumber *)second largest:(BOOL)largest {
  RDLNumericType type = MAX(first->_type, second->_type);
  if (type == RDLNumericTypeDecimal || RDLIsWholeType(type)) {
    NSComparisonResult c = NSOrderedSame;
    [first getComparison:&c withNumber:second];
    RDLNumber *picked = (c == NSOrderedDescending) == largest ? first : second;
    return type == RDLNumericTypeDecimal ? [RDLNumber numberWithDecimal:[picked exactDecimal]]
                                         : [RDLNumber numberWithWhole:picked->_whole type:type];
  }
  double x = [first doubleValue], y = [second doubleValue];
  double r = isnan(x) || isnan(y) ? NAN : largest ? MAX(x, y) : MIN(x, y);
  return type == RDLNumericTypeSingle ? [RDLNumber numberWithSingle:(float)r] : [RDLNumber numberWithDouble:r];
}

#pragma mark Writing

- (NSString *)description {
  switch (_type) {
  case RDLNumericTypeShort:
  case RDLNumericTypeInteger:
  case RDLNumericTypeLong:
    return [NSString stringWithFormat:@"%lld", (long long)_whole];
  case RDLNumericTypeDecimal:
    return RDLDecimalText(_decimal);
  case RDLNumericTypeSingle:
    return RDLGeneralNumberText(_floating, kRDLSingleSignificantDigits);
  default:
    return RDLGeneralNumberText(_floating, kRDLDoubleSignificantDigits);
  }
}

- (NSString *)textWithFormat:(NSString *)format
                     culture:(RDLNumberCulture *)culture
                     failure:(RDLNumberFailure *)failure {
  BOOL upper = NO;
  NSInteger precision = -1;
  RDLNumberFormatKind standard = RDLStandardNumberFormat(format, &upper, &precision);
  if (standard != RDLNumberFormatKindUnspecified)
    return RDLStandardNumberText(self, standard, upper, precision, culture, failure);
  return RDLCustomNumberText(self, format, culture);
}

- (NSString *)visualBasicTextInStyle:(RDLVisualBasicNumberStyle)style
                            decimals:(NSInteger)decimals
                         leadingZero:(RDLVisualBasicTriState)leadingZero
                         parentheses:(RDLVisualBasicTriState)parentheses
                            grouping:(RDLVisualBasicTriState)grouping
                             culture:(RDLNumberCulture *)culture {
  RDLNumberCulture *c = [culture copy];
  if (decimals == kRDLCultureDigits)
    decimals = style == RDLVisualBasicNumberStyleCurrency  ? c.currencyDigits
               : style == RDLVisualBasicNumberStylePercent ? kRDLDefaultPercentDecimalDigits
                                                           : kRDLDefaultNumberDecimalDigits;
  if (grouping == RDLVisualBasicTriStateFalse)
    c.groupSize = 0;
  if ([self isFloatingPoint] && !isfinite([self doubleValue]))
    return [self description];
  RDLFormatDigits *d = RDLDigitsOfNumber(self, [self type] == RDLNumericTypeSingle ? kRDLSingleSignificantDigits
                                                                                    : kRDLDoubleSignificantDigits);
  if (style == RDLVisualBasicNumberStylePercent && [d.figures length])
    d.point += kRDLPercentScalePlaces;
  d = RDLDigitsRounded(d, d.point + decimals);
  NSString *figures = RDLFixedFigures(d, decimals, YES, c);
  // Without its leading digit a fraction starts at its point: ".50".
  NSString *zeroPoint = [@"0" stringByAppendingString:c.decimalSeparator];
  if (leadingZero == RDLVisualBasicTriStateFalse && d.point <= 0 && [figures hasPrefix:zeroPoint])
    figures = [figures substringFromIndex:1];
  if (style == RDLVisualBasicNumberStyleNumber) {
    if (d.negative && parentheses == RDLVisualBasicTriStateTrue)
      return [NSString stringWithFormat:@"(%@)", figures];
    return RDLSigned(figures, d.negative, c);
  }
  NSString *positive = style == RDLVisualBasicNumberStyleCurrency ? c.currencyPattern : c.percentPattern;
  NSString *negative = style == RDLVisualBasicNumberStyleCurrency ? c.currencyNegativePattern : c.percentNegativePattern;
  if (parentheses == RDLVisualBasicTriStateTrue)
    negative = [NSString stringWithFormat:@"(%@)", positive];
  else if (parentheses == RDLVisualBasicTriStateFalse)
    negative = [@"-" stringByAppendingString:positive];
  return RDLInPattern(d.negative ? negative : positive, figures, d.negative, c);
}

@end
