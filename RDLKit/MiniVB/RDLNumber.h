#import <Foundation/Foundation.h>

// Exported where built for Windows, imported elsewhere.
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

// A VB numeric value with its type kept, which NSNumber does not do consistently across Cocoa and GNUstep; VB's rules turn on the type.
// Decimal is .NET's System.Decimal: 96-bit whole number, scale 0 to 28 (part of the value: 1.10D writes "1.10"), and sign. Booleans are not numbers here.

@class RDLNumberCulture;

// In widening order. Byte and SByte are carried as Short, UShort as Integer, UInteger as Long and ULong as Decimal.
typedef NS_ENUM(NSInteger, RDLNumericType) {
  RDLNumericTypeUnspecified = 0,  // not a number: text, a date, True or False, Nothing
  RDLNumericTypeShort,
  RDLNumericTypeInteger,
  RDLNumericTypeLong,
  RDLNumericTypeDecimal,
  RDLNumericTypeSingle,
  RDLNumericTypeDouble,
};

// An unsigned type is carried in the signed one that holds it, ULong in a Decimal.
typedef NS_ENUM(NSInteger, RDLConversionTarget) {
  RDLConversionTargetUnspecified = 0,
  RDLConversionTargetByte,
  RDLConversionTargetSByte,
  RDLConversionTargetShort,
  RDLConversionTargetUShort,
  RDLConversionTargetInteger,
  RDLConversionTargetUInteger,
  RDLConversionTargetLong,
  RDLConversionTargetULong,
  RDLConversionTargetSingle,
  RDLConversionTargetDouble,
  RDLConversionTargetDecimal,
};

// VB's Int is Floor, Fix is Truncate.
typedef NS_ENUM(NSInteger, RDLWholeRounding) {
  RDLWholeRoundingUnspecified = 0,
  RDLWholeRoundingFloor,     // down
  RDLWholeRoundingCeiling,   // up
  RDLWholeRoundingTruncate,  // toward zero
};

typedef NS_ENUM(NSInteger, RDLMidpointRounding) {
  RDLMidpointRoundingUnspecified = 0,  // to even, as .NET's default is
  RDLMidpointRoundingToEven,
  RDLMidpointRoundingAwayFromZero,
};

// Each is what .NET would throw instead.
typedef NS_ENUM(NSInteger, RDLNumberFailure) {
  RDLNumberFailureUnspecified = 0,  // no failure
  RDLNumberFailureOverflow,
  RDLNumberFailureDivisionByZero,
  RDLNumberFailureNotANumber,
  RDLNumberFailureDecimalRoundingDigits,
  RDLNumberFailureDoubleRoundingDigits,
  // D and X for a number that is not whole, R for one not Single or Double, or an unknown letter.
  RDLNumberFailureInvalidFormatSpecifier,
};

// As an expression's #Error carries it.
RDLKIT_EXPORT NSString *RDLNumberFailureMessage(RDLNumberFailure failure);

// UseDefault means the culture's own.
typedef NS_ENUM(NSInteger, RDLVisualBasicTriState) {
  RDLVisualBasicTriStateUnspecified = 0,
  RDLVisualBasicTriStateTrue,
  RDLVisualBasicTriStateFalse,
  RDLVisualBasicTriStateUseDefault,
};

typedef NS_ENUM(NSInteger, RDLVisualBasicNumberStyle) {
  RDLVisualBasicNumberStyleUnspecified = 0,
  RDLVisualBasicNumberStyleNumber,
  RDLVisualBasicNumberStyleCurrency,
  RDLVisualBasicNumberStylePercent,
};

@interface RDLNumber : NSObject <NSCopying>

#pragma mark Making one

+ (instancetype)numberWithShort:(int16_t)value;
+ (instancetype)numberWithInteger:(int32_t)value;
+ (instancetype)numberWithLong:(int64_t)value;
+ (instancetype)numberWithSingle:(float)value;
+ (instancetype)numberWithDouble:(double)value;
+ (instancetype)decimalWithLong:(int64_t)value;
+ (instancetype)decimalWithUnsignedLong:(uint64_t)value;
// nil when it does not fit the type.
+ (instancetype)numberWithWhole:(int64_t)value type:(RDLNumericType)type;
// Invariant culture, exact, rounded to even past 28 places as .NET reads it; nil when not a number or too large.
+ (instancetype)decimalWithText:(NSString *)text;
// As VB reads it for arithmetic with Option Strict off: grouping commas and a dollar sign allowed; nil when not a number.
+ (instancetype)doubleWithText:(NSString *)text;
// NSDecimalNumber as a Decimal, anything else by its encoding; nil for booleans.
+ (instancetype)numberWithFoundationNumber:(NSNumber *)number;
// nil for anything that is not a number.
+ (instancetype)numberFromValue:(id)value;

#pragma mark What it is

@property (nonatomic, readonly) RDLNumericType type;
@property (nonatomic, readonly) BOOL isWhole;
@property (nonatomic, readonly) BOOL isFloatingPoint;
@property (nonatomic, readonly) BOOL isNaN;
@property (nonatomic, readonly) BOOL isZero;
@property (nonatomic, readonly) BOOL isNegative;
@property (nonatomic, readonly) double doubleValue;
@property (nonatomic, readonly) float floatValue;
// As NSNumber's: truncated toward zero and clamped.
@property (nonatomic, readonly) long long longLongValue;
@property (nonatomic, readonly) NSInteger integerValue;
// 0 for any type but Decimal.
@property (nonatomic, readonly) NSUInteger scale;
// NSDecimalNumber for a Decimal.
@property (nonatomic, readonly) NSNumber *foundationNumber;

#pragma mark VB's operators

// As VB with Option Strict off, in the wider type: / gives a Double for whole numbers, \ a whole number (rounding to even into a Long first).
// Whole overflow and whole or Decimal division by zero fail; Single or Double give Infinity or NaN.
- (RDLNumber *)numberByAdding:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)numberBySubtracting:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)numberByMultiplyingBy:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)numberByDividingBy:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)numberByIntegerDividingBy:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)numberByModulo:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)numberByRaisingToPower:(RDLNumber *)other;
// Keeping the type; the smallest whole number of a type has neither.
- (RDLNumber *)negatedWithFailure:(RDLNumberFailure *)failure;
- (RDLNumber *)absoluteValueWithFailure:(RDLNumberFailure *)failure;
// Bitwise; a non-whole operand is rounded to even into a Long first.
- (RDLNumber *)numberByAnd:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)numberByOr:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)numberByXor:(RDLNumber *)other failure:(RDLNumberFailure *)failure;
- (RDLNumber *)bitwiseNotWithFailure:(RDLNumberFailure *)failure;

#pragma mark Comparing

// NO when either is NaN, which VB's comparisons take as unordered: every one but <> is False.
- (BOOL)getComparison:(NSComparisonResult *)result withNumber:(RDLNumber *)other;
// As .NET's CompareTo: NaN before every number.
- (NSComparisonResult)compare:(RDLNumber *)other;
// As VB's =: 1 equals 1.0, 1.10D equals 1.1D, NaN is not even itself. The hash agrees.
- (BOOL)isEqualToNumber:(RDLNumber *)other;

#pragma mark Converting

// Whole types round to even; into a Decimal a Double is taken at 15 significant digits and a Single at 7, as .NET does, so CDec(0.1 + 0.2) is 0.3.
- (RDLNumber *)numberConvertedTo:(RDLConversionTarget)target failure:(RDLNumberFailure *)failure;
// As a Decimal: what VB makes of True converted into an unsigned type.
+ (RDLNumber *)largestValueOfConversionTarget:(RDLConversionTarget)target;

#pragma mark Maths

- (RDLNumber *)wholePartTowardZero:(BOOL)towardZero;
// A whole number or Decimal gives a Decimal, anything else a Double, as .NET's overloads have it.
- (RDLNumber *)numberByRounding:(RDLWholeRounding)rounding;
// A whole number or Decimal as a Decimal (0 to 28 places), anything else as a Double (0 to 15).
- (RDLNumber *)numberRoundedToDigits:(NSInteger)digits
                            midpoint:(RDLMidpointRounding)midpoint
                             failure:(RDLNumberFailure *)failure;
// An Integer; NaN fails.
- (RDLNumber *)signWithFailure:(RDLNumberFailure *)failure;
// In the wider of the two types; NaN if either is.
+ (RDLNumber *)extremeOf:(RDLNumber *)first and:(RDLNumber *)second largest:(BOOL)largest;

#pragma mark Writing

// As .NET's ToString with no format (CStr): a Double at 15 significant digits, a Single at 7; a Decimal with its scale.
- (NSString *)description;
// nil and a failure for a standard format the type does not take.
- (NSString *)textWithFormat:(NSString *)format
                     culture:(RDLNumberCulture *)culture
                     failure:(RDLNumberFailure *)failure;
// `decimals` -1 means the culture's.
- (NSString *)visualBasicTextInStyle:(RDLVisualBasicNumberStyle)style
                            decimals:(NSInteger)decimals
                         leadingZero:(RDLVisualBasicTriState)leadingZero
                         parentheses:(RDLVisualBasicTriState)parentheses
                            grouping:(RDLVisualBasicTriState)grouping
                             culture:(RDLNumberCulture *)culture;

@end

// The platform's data for the culture, as .NET's NumberFormatInfo would give it.
@interface RDLNumberCulture : NSObject <NSCopying>
+ (instancetype)cultureForLocale:(NSLocale *)locale;
@property (nonatomic, copy) NSString *decimalSeparator, *groupSeparator, *minusSign, *plusSign;
@property (nonatomic, copy) NSString *currencySymbol, *percentSymbol, *perMilleSymbol;
@property (nonatomic, copy) NSString *currencyPattern, *currencyNegativePattern, *percentPattern, *percentNegativePattern;
@property (nonatomic) NSInteger currencyDigits, groupSize, secondaryGroupSize;
@end
