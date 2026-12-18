/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What the parts of RDLNumber.m share with each other and no one else.
#import "RDLNumber.h"
#import "RDLExpression.h"
#import "RDLKeptCulture.h"
#import <math.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>

// How many significant digits .NET Framework writes a Double and a Single in
// when no format is given, and the exponent below which, as at or above the
// digit count, it switches to scientific notation.
// Room for "%.*e" of any double at those digits: sign, digits, point, exponent.
enum { kRDLScientificTextCapacity = 32 };

typedef NS_ENUM(NSInteger, RDLDecimalParse) {
  RDLDecimalParseUnspecified = 0,
  RDLDecimalParseNumber,
  RDLDecimalParseNotANumber,
  RDLDecimalParseOverflow,
};

// A number as the digits formatting works on: its significant figures, with no
// zeros leading or trailing (none at all for zero), how many of them come
// before the decimal point -- which may be none, or more than there are -- and
// its sign. 1234.5 is "12345" with the point after 4; 0.05 is "5" with it at -1.
@interface RDLFormatDigits : NSObject
@property (nonatomic) BOOL negative;
@property (nonatomic, copy) NSString *figures;
@property (nonatomic) NSInteger point;
@end

// How places dropped from a whole number round what is kept.
typedef NS_ENUM(NSInteger, RDLDropRounding) {
  RDLDropRoundingUnspecified = 0,
  RDLDropRoundingToEven,
  RDLDropRoundingAwayFromZero,  // a half up, in magnitude
  RDLDropRoundingTowardZero,    // not at all
  RDLDropRoundingUp,            // up whenever anything was dropped, in magnitude
};

static const int kRDLDoubleSignificantDigits = 15;

static const int kRDLSingleSignificantDigits = 7;

static const long kRDLLowestExponentWrittenScientific = -5;

// The most places Math.Round takes for a Decimal and for a Double, and how
// large a Double can be before .NET leaves it as it is.
static const NSInteger kRDLDecimalRoundingDigitsLimit = 28;

static const NSInteger kRDLDoubleRoundingDigitsLimit = 15;

static const double kRDLDoubleRoundingMagnitudeLimit = 1e16;

void RDLFail(RDLNumberFailure *failure, RDLNumberFailure why);

// A whole number of up to 256 bits, least significant limb first: room for the
// product of two Decimal mantissas, or one scaled up by ten to the 28th, which
// is as wide as Decimal arithmetic gets before it rounds.
typedef unsigned __int128 RDLUInt128;

static const unsigned kRDLLimbBits = 64;

static const uint64_t kRDLTen = 10;

typedef struct {
  RDLUInt128 mantissa;
  unsigned scale;
  BOOL negative;
} RDLDecimal;

RDLDecimal RDLDecimalWithMagnitude(RDLUInt128 magnitude, BOOL negative);

RDLDecimal RDLDecimalWithLong(int64_t v);

BOOL RDLDecimalAdd(RDLDecimal a, RDLDecimal b, RDLDecimal *out);

BOOL RDLDecimalMultiply(RDLDecimal a, RDLDecimal b, RDLDecimal *out);

RDLNumberFailure RDLDecimalDivide(RDLDecimal a, RDLDecimal b, RDLDecimal *out);

RDLNumberFailure RDLDecimalModulo(RDLDecimal a, RDLDecimal b, RDLDecimal *out);

NSComparisonResult RDLDecimalCompare(RDLDecimal a, RDLDecimal b);

RDLDecimal RDLDecimalRounded(RDLDecimal d, unsigned places, RDLDropRounding rounding);

RDLDecimal RDLDecimalWhole(RDLDecimal d, RDLWholeRounding rounding);

double RDLDecimalDouble(RDLDecimal d);

NSString *RDLDecimalText(RDLDecimal d);

RDLDecimalParse RDLDecimalFromText(NSString *text, RDLDecimal *out);

RDLNumberFailure RDLDecimalFromDouble(double input, BOOL single, RDLDecimal *out);

NSString *RDLGeneralNumberText(double d, int digits);

// A standard number format's letter: C, D, E, F, G, N, P, R or X. Unsupported
// is a letter and digits that .NET does not know, which it refuses.
typedef NS_ENUM(NSInteger, RDLNumberFormatKind) {
  RDLNumberFormatKindUnspecified = 0,
  RDLNumberFormatKindCurrency,
  RDLNumberFormatKindDecimal,
  RDLNumberFormatKindExponent,
  RDLNumberFormatKindFixed,
  RDLNumberFormatKindGeneral,
  RDLNumberFormatKindNumber,
  RDLNumberFormatKindPercent,
  RDLNumberFormatKindRoundTrip,
  RDLNumberFormatKindHexadecimal,
  RDLNumberFormatKindUnsupported,
};

// The decimals .NET gives N, F and P, and E, when none are asked for; the
// currency's own come from the culture.
static const NSInteger kRDLDefaultNumberDecimalDigits = 2;

static const NSInteger kRDLDefaultPercentDecimalDigits = 2;

// A percentage is the number a hundred times over: its point two places on.
static const NSInteger kRDLPercentScalePlaces = 2;

// The places FormatNumber and the others take when asked for the culture's.
static const NSInteger kRDLCultureDigits = -1;

RDLNumberFormatKind RDLStandardNumberFormat(NSString *format, BOOL *upper, NSInteger *precision);

RDLFormatDigits *RDLDigitsOfNumber(RDLNumber *n, NSInteger significant);

RDLFormatDigits *RDLDigitsRounded(RDLFormatDigits *d, NSInteger keep);

NSString *RDLFixedFigures(RDLFormatDigits *d, NSInteger decimals, BOOL grouped, RDLNumberCulture *c);

NSString *RDLSigned(NSString *text, BOOL negative, RDLNumberCulture *c);

NSString *RDLInPattern(NSString *pattern, NSString *figures, BOOL negative, RDLNumberCulture *c);

NSString *RDLStandardNumberText(RDLNumber *n, RDLNumberFormatKind kind, BOOL upper, NSInteger precision,
                                       RDLNumberCulture *c, RDLNumberFailure *failure);

NSString *RDLCustomNumberText(RDLNumber *n, NSString *format, RDLNumberCulture *c);
