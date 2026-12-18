#import "RDLNumber.h"
#import "RDLExpression.h"
#import "RDLKeptCulture.h"
#import <math.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import "RDLNumberInternal.h"

#pragma mark - Limits and messages

NSString *RDLNumberFailureMessage(RDLNumberFailure failure) {
  switch (failure) {
  case RDLNumberFailureOverflow:
    return @"Arithmetic operation resulted in an overflow.";
  case RDLNumberFailureDivisionByZero:
    return @"Attempted to divide by zero.";
  case RDLNumberFailureNotANumber:
    return @"Function does not accept floating point Not-a-Number values.";
  case RDLNumberFailureDecimalRoundingDigits:
    return [NSString stringWithFormat:@"Rounding digits must be between 0 and %ld, inclusive.",
                                      (long)kRDLDecimalRoundingDigitsLimit];
  case RDLNumberFailureDoubleRoundingDigits:
    return [NSString stringWithFormat:@"Rounding digits must be between 0 and %ld, inclusive.",
                                      (long)kRDLDoubleRoundingDigitsLimit];
  case RDLNumberFailureInvalidFormatSpecifier:
    return @"Format specifier was invalid.";
  default:
    return @"";
  }
}

void RDLFail(RDLNumberFailure *failure, RDLNumberFailure why) {
  if (failure)
    *failure = why;
}

#pragma mark - Wide whole numbers

enum { kRDLWideLimbCount = 4 };

typedef struct {
  uint64_t limb[kRDLWideLimbCount];
} RDLWide;

// Ten to the powers that fit in one limb, 10^0 to 10^19.
static const uint64_t kRDLPowersOfTen[] = {
  1ULL, 10ULL, 100ULL, 1000ULL, 10000ULL, 100000ULL, 1000000ULL, 10000000ULL, 100000000ULL, 1000000000ULL,
  10000000000ULL, 100000000000ULL, 1000000000000ULL, 10000000000000ULL, 100000000000000ULL,
  1000000000000000ULL, 10000000000000000ULL, 100000000000000000ULL, 1000000000000000000ULL,
  10000000000000000000ULL,
};
static const unsigned kRDLLargestLimbPowerOfTen = 19;

static RDLWide RDLWideFrom128(RDLUInt128 v) {
  RDLWide w = {{(uint64_t)v, (uint64_t)(v >> kRDLLimbBits), 0, 0}};
  return w;
}

static RDLUInt128 RDLWideTo128(RDLWide w) {
  return ((RDLUInt128)w.limb[1] << kRDLLimbBits) | w.limb[0];
}

static BOOL RDLWideIsZero(RDLWide w) {
  return (w.limb[0] | w.limb[1] | w.limb[2] | w.limb[3]) == 0;
}

static int RDLWideCompare(RDLWide a, RDLWide b) {
  for (NSUInteger i = kRDLWideLimbCount; i-- > 0;) {
    if (a.limb[i] != b.limb[i])
      return a.limb[i] < b.limb[i] ? -1 : 1;
  }
  return 0;
}

static RDLWide RDLWideAdd(RDLWide a, RDLWide b) {
  RDLWide r = {{0, 0, 0, 0}};
  RDLUInt128 carry = 0;
  for (NSUInteger i = 0; i < kRDLWideLimbCount; i++) {
    carry += (RDLUInt128)a.limb[i] + b.limb[i];
    r.limb[i] = (uint64_t)carry;
    carry >>= kRDLLimbBits;
  }
  return r;
}

// a - b, for a no smaller than b.
static RDLWide RDLWideSubtract(RDLWide a, RDLWide b) {
  RDLWide r = {{0, 0, 0, 0}};
  uint64_t borrow = 0;
  for (NSUInteger i = 0; i < kRDLWideLimbCount; i++) {
    RDLUInt128 take = (RDLUInt128)b.limb[i] + borrow;
    borrow = (RDLUInt128)a.limb[i] < take ? 1 : 0;
    r.limb[i] = (uint64_t)((RDLUInt128)a.limb[i] - take);
  }
  return r;
}

static RDLWide RDLWideMultiplySmall(RDLWide a, uint64_t m) {
  RDLWide r = {{0, 0, 0, 0}};
  RDLUInt128 carry = 0;
  for (NSUInteger i = 0; i < kRDLWideLimbCount; i++) {
    carry += (RDLUInt128)a.limb[i] * m;
    r.limb[i] = (uint64_t)carry;
    carry >>= kRDLLimbBits;
  }
  return r;
}

// The product, kept to 256 bits; a Decimal's never needs more than 192.
static RDLWide RDLWideMultiply(RDLWide a, RDLWide b) {
  RDLWide r = {{0, 0, 0, 0}};
  for (NSUInteger i = 0; i < kRDLWideLimbCount; i++) {
    RDLUInt128 carry = 0;
    for (NSUInteger j = 0; i + j < kRDLWideLimbCount; j++) {
      carry += (RDLUInt128)a.limb[i] * b.limb[j] + r.limb[i + j];
      r.limb[i + j] = (uint64_t)carry;
      carry >>= kRDLLimbBits;
    }
  }
  return r;
}

// Divides in place by a one-limb divisor, and returns the remainder.
static uint64_t RDLWideDivideSmall(RDLWide *a, uint64_t d) {
  RDLUInt128 remainder = 0;
  for (NSUInteger i = kRDLWideLimbCount; i-- > 0;) {
    remainder = (remainder << kRDLLimbBits) | a->limb[i];
    a->limb[i] = (uint64_t)(remainder / d);
    remainder %= d;
  }
  return (uint64_t)remainder;
}

static NSUInteger RDLWideBitLength(RDLWide a) {
  for (NSUInteger i = kRDLWideLimbCount; i-- > 0;) {
    if (a.limb[i])
      return i * kRDLLimbBits + (kRDLLimbBits - (NSUInteger)__builtin_clzll(a.limb[i]));
  }
  return 0;
}

// Quotient and remainder of a by b, b not zero: shift and subtract, from a's
// highest bit.
static void RDLWideDivide(RDLWide a, RDLWide b, RDLWide *quotient, RDLWide *remainder) {
  RDLWide q = {{0, 0, 0, 0}}, r = {{0, 0, 0, 0}};
  for (NSUInteger bit = RDLWideBitLength(a); bit-- > 0;) {
    for (NSUInteger i = kRDLWideLimbCount - 1; i > 0; i--)
      r.limb[i] = (r.limb[i] << 1) | (r.limb[i - 1] >> (kRDLLimbBits - 1));
    r.limb[0] = (r.limb[0] << 1) | ((a.limb[bit / kRDLLimbBits] >> (bit % kRDLLimbBits)) & 1);
    if (RDLWideCompare(r, b) >= 0) {
      r = RDLWideSubtract(r, b);
      q.limb[bit / kRDLLimbBits] |= 1ULL << (bit % kRDLLimbBits);
    }
  }
  *quotient = q;
  *remainder = r;
}

static RDLWide RDLWideTimesPowerOfTen(RDLWide a, unsigned exponent) {
  while (exponent > 0) {
    unsigned step = MIN(exponent, kRDLLargestLimbPowerOfTen);
    a = RDLWideMultiplySmall(a, kRDLPowersOfTen[step]);
    exponent -= step;
  }
  return a;
}

// `value` with its last `places` decimal digits dropped, rounded as asked;
// `sticky` says digits below those were dropped already and were not all zero.
static RDLWide RDLWideDropPlaces(RDLWide value, unsigned places, RDLDropRounding rounding, BOOL sticky) {
  if (places == 0)
    return value;
  unsigned rest = places - 1;
  while (rest > 0) {
    unsigned step = MIN(rest, kRDLLargestLimbPowerOfTen);
    sticky |= RDLWideDivideSmall(&value, kRDLPowersOfTen[step]) != 0;
    rest -= step;
  }
  uint64_t digit = RDLWideDivideSmall(&value, kRDLTen);
  const uint64_t half = kRDLTen / 2;
  BOOL up = NO;
  switch (rounding) {
  case RDLDropRoundingToEven:
    up = digit > half || (digit == half && (sticky || (value.limb[0] & 1)));
    break;
  case RDLDropRoundingAwayFromZero:
    up = digit >= half;
    break;
  case RDLDropRoundingUp:
    up = digit != 0 || sticky;
    break;
  default:
    break;
  }
  return up ? RDLWideAdd(value, RDLWideFrom128(1)) : value;
}

#pragma mark - .NET's Decimal

// System.Decimal: a 96-bit magnitude, 0 to 28 places after the point, a sign.
static const unsigned kRDLDecimalScaleLimit = 28;
static const unsigned kRDLDecimalMantissaBits = 96;
// A text's significant digits beyond this many are only noted as there: 10^76
// still fits in the 256 bits a wide number has.
static const NSUInteger kRDLParsedDigitsLimit = 76;
// An exponent in text past this is certainly an overflow, or certainly zero.
static const long kRDLParsedExponentLimit = 1000;

static BOOL RDLWideFitsDecimal(RDLWide w) {
  return RDLWideBitLength(w) <= kRDLDecimalMantissaBits;
}

// A magnitude at `scale` places made a Decimal as .NET makes a result one:
// places dropped, rounding to even, until there are at most 28 and the rest
// fits in 96 bits. NO when not even the whole part fits: the overflow.
static BOOL RDLDecimalFromWide(RDLWide magnitude, unsigned scale, BOOL negative, BOOL sticky, RDLDecimal *out) {
  unsigned drop = scale > kRDLDecimalScaleLimit ? scale - kRDLDecimalScaleLimit : 0;
  for (;;) {
    RDLWide kept = RDLWideDropPlaces(magnitude, drop, RDLDropRoundingToEven, sticky);
    if (RDLWideFitsDecimal(kept)) {
      out->mantissa = RDLWideTo128(kept);
      out->scale = scale - drop;
      out->negative = negative && out->mantissa != 0;
      return YES;
    }
    if (drop >= scale)
      return NO;
    drop += 1;
  }
}

RDLDecimal RDLDecimalWithMagnitude(RDLUInt128 magnitude, BOOL negative) {
  RDLDecimal d = {magnitude, 0, negative && magnitude != 0};
  return d;
}

RDLDecimal RDLDecimalWithLong(int64_t v) {
  // The magnitude of the smallest Long is one more than the largest.
  RDLUInt128 magnitude = v < 0 ? (RDLUInt128)(-(v + 1)) + 1 : (RDLUInt128)v;
  return RDLDecimalWithMagnitude(magnitude, v < 0);
}

static RDLWide RDLDecimalAligned(RDLDecimal d, unsigned scale) {
  return RDLWideTimesPowerOfTen(RDLWideFrom128(d.mantissa), scale - d.scale);
}

static RDLDecimal RDLDecimalWithoutTrailingZeros(RDLDecimal d);

BOOL RDLDecimalAdd(RDLDecimal a, RDLDecimal b, RDLDecimal *out) {
  unsigned scale = MAX(a.scale, b.scale);
  RDLWide x = RDLDecimalAligned(a, scale), y = RDLDecimalAligned(b, scale);
  if (a.negative == b.negative)
    return RDLDecimalFromWide(RDLWideAdd(x, y), scale, a.negative, NO, out);
  if (RDLWideCompare(x, y) >= 0)
    return RDLDecimalFromWide(RDLWideSubtract(x, y), scale, a.negative, NO, out);
  return RDLDecimalFromWide(RDLWideSubtract(y, x), scale, b.negative, NO, out);
}

// The product at the operands' scales together: 1.000D * 1.000D is 1.000000.
// .NET multiplies two mantissas of 32 bits apart from wider ones, and the two
// ways part over a product of zero: the narrow way keeps its scale, 0.00D * 5D
// being 0.00, unless the places are past any rounding reaching them; the wide
// way makes it a plain 0.
BOOL RDLDecimalMultiply(RDLDecimal a, RDLDecimal b, RDLDecimal *out) {
  unsigned scale = a.scale + b.scale;
  BOOL narrow = a.mantissa <= UINT32_MAX && b.mantissa <= UINT32_MAX;
  RDLWide product = RDLWideMultiply(RDLWideFrom128(a.mantissa), RDLWideFrom128(b.mantissa));
  if (narrow ? scale > kRDLDecimalScaleLimit + kRDLLargestLimbPowerOfTen : RDLWideIsZero(product)) {
    RDLDecimal zero = {0, 0, NO};
    *out = zero;
    return YES;
  }
  return RDLDecimalFromWide(product, scale, a.negative != b.negative, NO, out);
}

// As .NET divides: the whole quotient, then a digit at a time while the
// quotient still fits and has fewer than 28 places, the last one rounded to
// even by what remains. A quotient that took more places than the operands had
// loses the zeros ending it; an exact one keeps its scale. 1D / 3D has 28
// threes, 1.0D / 4D is 0.25, 10.00D / 4D is 2.50.
RDLNumberFailure RDLDecimalDivide(RDLDecimal a, RDLDecimal b, RDLDecimal *out) {
  if (b.mantissa == 0)
    return RDLNumberFailureDivisionByZero;
  RDLWide divisor = RDLWideFrom128(b.mantissa), quotient, remainder;
  RDLWideDivide(RDLWideFrom128(a.mantissa), divisor, &quotient, &remainder);
  int scale = (int)a.scale - (int)b.scale;
  BOOL inexact = NO;
  while (scale < 0 || (!RDLWideIsZero(remainder) && scale < (int)kRDLDecimalScaleLimit)) {
    inexact |= !RDLWideIsZero(remainder);
    RDLWide digit, rest;
    RDLWideDivide(RDLWideMultiplySmall(remainder, kRDLTen), divisor, &digit, &rest);
    RDLWide longer = RDLWideAdd(RDLWideMultiplySmall(quotient, kRDLTen), digit);
    if (!RDLWideFitsDecimal(longer)) {
      if (scale < 0)
        return RDLNumberFailureOverflow;
      break;
    }
    quotient = longer;
    remainder = rest;
    scale += 1;
  }
  if (!RDLWideIsZero(remainder)) {
    inexact = YES;
    // What remains against what the divisor still lacks: more is past half.
    int half = RDLWideCompare(remainder, RDLWideSubtract(divisor, remainder));
    if (half > 0 || (half == 0 && (quotient.limb[0] & 1)))
      quotient = RDLWideAdd(quotient, RDLWideFrom128(1));
  }
  if (!RDLDecimalFromWide(quotient, (unsigned)scale, a.negative != b.negative, NO, out))
    return RDLNumberFailureOverflow;
  if (inexact)
    *out = RDLDecimalWithoutTrailingZeros(*out);
  return RDLNumberFailureUnspecified;
}

// .NET's %: what is left of the dividend, with its sign, at the larger scale
// -- but a dividend smaller than the divisor is what is left, scale and all.
RDLNumberFailure RDLDecimalModulo(RDLDecimal a, RDLDecimal b, RDLDecimal *out) {
  if (b.mantissa == 0)
    return RDLNumberFailureDivisionByZero;
  unsigned scale = MAX(a.scale, b.scale);
  RDLWide dividend = RDLDecimalAligned(a, scale), divisor = RDLDecimalAligned(b, scale);
  if (RDLWideCompare(dividend, divisor) < 0) {
    *out = a;
    return RDLNumberFailureUnspecified;
  }
  RDLWide quotient, remainder;
  RDLWideDivide(dividend, divisor, &quotient, &remainder);
  return RDLDecimalFromWide(remainder, scale, a.negative, NO, out) ? RDLNumberFailureUnspecified
                                                                  : RDLNumberFailureOverflow;
}

NSComparisonResult RDLDecimalCompare(RDLDecimal a, RDLDecimal b) {
  BOOL aNegative = a.negative && a.mantissa != 0, bNegative = b.negative && b.mantissa != 0;
  if (a.mantissa == 0 && b.mantissa == 0)
    return NSOrderedSame;
  if (aNegative != bNegative)
    return aNegative ? NSOrderedAscending : NSOrderedDescending;
  unsigned scale = MAX(a.scale, b.scale);
  int c = RDLWideCompare(RDLDecimalAligned(a, scale), RDLDecimalAligned(b, scale));
  if (aNegative)
    c = -c;
  return c < 0 ? NSOrderedAscending : c > 0 ? NSOrderedDescending : NSOrderedSame;
}

// To at most `places` places; a Decimal with fewer keeps them all.
RDLDecimal RDLDecimalRounded(RDLDecimal d, unsigned places, RDLDropRounding rounding) {
  if (d.scale <= places)
    return d;
  RDLWide kept = RDLWideDropPlaces(RDLWideFrom128(d.mantissa), d.scale - places, rounding, NO);
  d.mantissa = RDLWideTo128(kept);
  d.scale = places;
  d.negative = d.negative && d.mantissa != 0;
  return d;
}

// Floor, Ceiling or Truncate, to no places at all.
RDLDecimal RDLDecimalWhole(RDLDecimal d, RDLWholeRounding rounding) {
  RDLDropRounding drop = RDLDropRoundingTowardZero;
  if (rounding == RDLWholeRoundingFloor && d.negative)
    drop = RDLDropRoundingUp;
  if (rounding == RDLWholeRoundingCeiling && !d.negative)
    drop = RDLDropRoundingUp;
  return RDLDecimalRounded(d, 0, drop);
}

// The same value with no zeros ending its places: what .NET makes of a
// Double taken into a Decimal.
static RDLDecimal RDLDecimalWithoutTrailingZeros(RDLDecimal d) {
  while (d.scale > 0 && d.mantissa % kRDLTen == 0) {
    d.mantissa /= kRDLTen;
    d.scale -= 1;
  }
  return d;
}

double RDLDecimalDouble(RDLDecimal d) {
  double magnitude = (double)d.mantissa / pow((double)kRDLTen, (double)d.scale);
  return d.negative ? -magnitude : magnitude;
}

// Room for the digits of any 96-bit magnitude, and more.
enum { kRDLMagnitudeDigitsCapacity = 48 };

static NSString *RDLDecimalMagnitudeDigits(RDLUInt128 m) {
  char buffer[kRDLMagnitudeDigitsCapacity];
  size_t at = sizeof buffer - 1;
  buffer[at] = '\0';
  do {
    buffer[--at] = (char)('0' + (int)(m % kRDLTen));
    m /= kRDLTen;
  } while (m);
  return [NSString stringWithUTF8String:buffer + at];
}

// The digits with the point where the scale puts it, and a sign when it is
// not zero: 1.10, -0.05, 100.
NSString *RDLDecimalText(RDLDecimal d) {
  NSString *digits = RDLDecimalMagnitudeDigits(d.mantissa);
  if (d.scale > 0) {
    if ([digits length] <= d.scale)
      digits = [[@"" stringByPaddingToLength:d.scale + 1 - [digits length] withString:@"0" startingAtIndex:0]
          stringByAppendingString:digits];
    NSUInteger point = [digits length] - d.scale;
    digits = [NSString stringWithFormat:@"%@.%@", [digits substringToIndex:point], [digits substringFromIndex:point]];
  }
  return d.negative && d.mantissa != 0 ? [@"-" stringByAppendingString:digits] : digits;
}

// Text as a Decimal, exactly: a sign, digits, a point, an exponent, spaces
// around; digits past 28 places rounded to even, as .NET reads one.
RDLDecimalParse RDLDecimalFromText(NSString *text, RDLDecimal *out) {
  NSString *t = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSUInteger n = [t length], i = 0;
  BOOL negative = NO;
  if (i < n && ([t characterAtIndex:i] == '-' || [t characterAtIndex:i] == '+'))
    negative = [t characterAtIndex:i++] == '-';
  RDLWide magnitude = {{0, 0, 0, 0}};
  NSUInteger kept = 0, digits = 0;
  long exponent = 0;
  BOOL sticky = NO, point = NO;
  for (; i < n; i++) {
    unichar c = [t characterAtIndex:i];
    if (c == '.' && !point) {
      point = YES;
      continue;
    }
    if (c < '0' || c > '9')
      break;
    digits += 1;
    if (kept == 0 && c == '0') {
      if (point)
        exponent -= 1;
      continue;
    }
    if (kept < kRDLParsedDigitsLimit) {
      magnitude = RDLWideAdd(RDLWideMultiplySmall(magnitude, kRDLTen), RDLWideFrom128((RDLUInt128)(c - '0')));
      kept += 1;
      if (point)
        exponent -= 1;
    } else {
      sticky |= c != '0';
      if (!point)
        exponent += 1;
    }
  }
  if (digits == 0)
    return RDLDecimalParseNotANumber;
  if (i < n && ([t characterAtIndex:i] == 'e' || [t characterAtIndex:i] == 'E')) {
    i += 1;
    BOOL negativeExponent = NO;
    if (i < n && ([t characterAtIndex:i] == '-' || [t characterAtIndex:i] == '+'))
      negativeExponent = [t characterAtIndex:i++] == '-';
    long written = 0;
    NSUInteger start = i;
    for (; i < n && [t characterAtIndex:i] >= '0' && [t characterAtIndex:i] <= '9'; i++)
      written = MIN(written * (long)kRDLTen + ([t characterAtIndex:i] - '0'), kRDLParsedExponentLimit);
    if (i == start)
      return RDLDecimalParseNotANumber;
    exponent += negativeExponent ? -written : written;
  }
  if (i != n)
    return RDLDecimalParseNotANumber;
  if (RDLWideIsZero(magnitude)) {
    unsigned scale = exponent < 0 ? (unsigned)MIN(-exponent, (long)kRDLDecimalScaleLimit) : 0;
    RDLDecimal zero = {0, scale, NO};
    *out = zero;
    return RDLDecimalParseNumber;
  }
  if (exponent > 0) {
    if (exponent > (long)(kRDLParsedDigitsLimit - kept))
      return RDLDecimalParseOverflow;
    magnitude = RDLWideTimesPowerOfTen(magnitude, (unsigned)exponent);
    exponent = 0;
  }
  unsigned scale = (unsigned)(-exponent);
  // So far below the smallest place that nothing of it survives rounding.
  if (scale > kRDLDecimalScaleLimit + kRDLParsedDigitsLimit) {
    RDLDecimal zero = {0, kRDLDecimalScaleLimit, NO};
    *out = zero;
    return RDLDecimalParseNumber;
  }
  return RDLDecimalFromWide(magnitude, scale, negative, sticky, out) ? RDLDecimalParseNumber : RDLDecimalParseOverflow;
}

// The significant digits .NET keeps of a Double and of a Single it takes into
// a Decimal, and the binary exponents past which one is too small to leave
// anything or too large to fit.
static const int kRDLDoubleDecimalDigits = 15;
static const int kRDLSingleDecimalDigits = 7;
static const int kRDLDoubleBelowDecimal = -94;
static const int kRDLSingleBelowDecimal = -95;
static const int kRDLAboveDecimal = 96;
// log10(2) as a 16-bit fraction, for guessing a power of ten from a binary
// exponent the way .NET does.
static const int kRDLLog10Of2Fraction = 19728;
static const int kRDLLog10Of2Shift = 16;
// The powers of ten .NET scales by, as the Doubles its table writes them; a
// computed pow() need not land on the same ones.
static const double kRDLDoublePowersOfTen[] = {
  1e0,  1e1,  1e2,  1e3,  1e4,  1e5,  1e6,  1e7,  1e8,  1e9,  1e10, 1e11, 1e12, 1e13, 1e14,
  1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22, 1e23, 1e24, 1e25, 1e26, 1e27, 1e28,
};

// A Double or a Single into a Decimal as .NET's VarDecFromR8 and VarDecFromR4
// take one: scaled by a power of ten, as a Double, to a whole number of 15 or 7
// digits, rounded to even there, then the zeros ending it taken back out of the
// scale. That scaling is binary arithmetic, so the last digit is .NET's and not
// always the correctly rounded one: CDec(661777.4807356275) is 661777.480735628.
RDLNumberFailure RDLDecimalFromDouble(double input, BOOL single, RDLDecimal *out) {
  if (!isfinite(input))
    return RDLNumberFailureOverflow;
  int digits = single ? kRDLSingleDecimalDigits : kRDLDoubleDecimalDigits;
  // The exponent .NET reads off the bits is frexp's: 1 for 1.0.
  int exponent = 0;
  frexp(input, &exponent);
  if (exponent < (single ? kRDLSingleBelowDecimal : kRDLDoubleBelowDecimal) || input == 0) {
    RDLDecimal zero = {0, 0, NO};
    *out = zero;
    return RDLNumberFailureUnspecified;
  }
  if (exponent > kRDLAboveDecimal)
    return RDLNumberFailureOverflow;
  double value = fabs(input);
  double limit = kRDLDoublePowersOfTen[digits], floor = kRDLDoublePowersOfTen[digits - 1];
  int power = (digits - 1) - ((exponent * kRDLLog10Of2Fraction) >> kRDLLog10Of2Shift);
  if (power >= 0) {
    power = MIN(power, (int)kRDLDecimalScaleLimit);
    value *= kRDLDoublePowersOfTen[power];
  } else if (power != -1 || value >= limit) {
    value /= kRDLDoublePowersOfTen[-power];
  } else {
    power = 0;
  }
  if (value < floor && power < (int)kRDLDecimalScaleLimit) {
    value *= (double)kRDLTen;
    power += 1;
  }
  uint64_t mantissa = (uint64_t)(int64_t)value;
  double fraction = value - (double)(int64_t)mantissa;
  const double half = 0.5;
  if (fraction > half || (fraction == half && (mantissa & 1)))
    mantissa += 1;
  if (mantissa == 0) {
    RDLDecimal zero = {0, 0, NO};
    *out = zero;
    return RDLNumberFailureUnspecified;
  }
  RDLDecimal d = {mantissa, 0, input < 0};
  if (power < 0) {
    RDLWide scaled = RDLWideTimesPowerOfTen(RDLWideFrom128(mantissa), (unsigned)-power);
    if (!RDLWideFitsDecimal(scaled))
      return RDLNumberFailureOverflow;
    d.mantissa = RDLWideTo128(scaled);
  } else {
    // Only as many zeros as the digits allow can be factored out, and never
    // more than the power put in.
    unsigned most = (unsigned)MIN(power, digits - 1);
    d.scale = (unsigned)power;
    while (most > 0 && d.mantissa % kRDLTen == 0) {
      d.mantissa /= kRDLTen;
      d.scale -= 1;
      most -= 1;
    }
  }
  *out = d;
  return RDLNumberFailureUnspecified;
}
