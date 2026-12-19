/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Shared by RDLNumber.m's parts only.
#import "RDLNumber.h"
#import "RDLExpression.h"
#import "RDLKeptCulture.h"
#import <math.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>

// .NET Framework's default significant digits for Double and Single, and where it switches to scientific notation.
enum { kRDLScientificTextCapacity = 32 };

typedef NS_ENUM(NSInteger, RDLDecimalParse) {
  RDLDecimalParseUnspecified = 0,
  RDLDecimalParseNumber,
  RDLDecimalParseNotANumber,
  RDLDecimalParseOverflow,
};

// 1234.5 is "12345" with the point after 4; 0.05 is "5" with it at -1; zero has no digits.
@interface RDLFormatDigits : NSObject
@property (nonatomic) BOOL negative;
@property (nonatomic, copy) NSString *figures;
@property (nonatomic) NSInteger point;
@end

typedef NS_ENUM(NSInteger, RDLDropRounding) {
  RDLDropRoundingUnspecified = 0,
  RDLDropRoundingToEven,
  RDLDropRoundingAwayFromZero,  // a half up, in magnitude
  RDLDropRoundingTowardZero,
  RDLDropRoundingUp,            // up whenever anything was dropped, in magnitude
};

static const int kRDLDoubleSignificantDigits = 15;

static const int kRDLSingleSignificantDigits = 7;

static const long kRDLLowestExponentWrittenScientific = -5;

// Math.Round's limits for Decimal and Double, and the size above which .NET leaves a Double as it is.
static const NSInteger kRDLDecimalRoundingDigitsLimit = 28;

static const NSInteger kRDLDoubleRoundingDigitsLimit = 15;

static const double kRDLDoubleRoundingMagnitudeLimit = 1e16;

void RDLFail(RDLNumberFailure *failure, RDLNumberFailure why);

// Room for the product of two Decimal mantissas, least significant limb first.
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

// Unsupported is a letter and digits .NET refuses.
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

// .NET's default decimals for N, F, P and E; the currency's come from the culture.
static const NSInteger kRDLDefaultNumberDecimalDigits = 2;

static const NSInteger kRDLDefaultPercentDecimalDigits = 2;

static const NSInteger kRDLPercentScalePlaces = 2;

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
