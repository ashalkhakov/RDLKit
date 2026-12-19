/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What the files of the runtime library share; the machine sees it through RDLBytecode.h.
#import <Foundation/Foundation.h>
#import <math.h>
#import "RDLExpressionInternal.h"
#import "RDLValueBoxing.h"
#import "RDLBytecode.h"
#import "RDLCode.h"
#import "RDLExpressionCatalog.h"
#import "RDLReport.h"
#import "RDLCompatibility.h"
#import "RDLLayoutEngine.h"
#import "RDLParameterValues.h"

// Exported where built for Windows, imported elsewhere.
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

#pragma mark - Vocabularies

// VB's conversion functions take True as -1 and read any number from text; .NET's Convert takes True as 1 and reads only whole numbers into whole types.
typedef NS_ENUM(NSInteger, RDLConversionStyle) {
  RDLConversionStyleUnspecified = 0,
  RDLConversionStyleVisualBasic,
  RDLConversionStyleDotNet,
};

typedef NS_ENUM(NSInteger, RDLDateFormatName) {
  RDLDateFormatNameGeneralDate = 0,
  RDLDateFormatNameLongDate = 1,
  RDLDateFormatNameShortDate = 2,
  RDLDateFormatNameLongTime = 3,
  RDLDateFormatNameShortTime = 4,
};

// Binary is ordinal and case-sensitive (the Option Compare Binary default); Text ignores case.
typedef NS_ENUM(NSInteger, RDLCompareMethod) {
  RDLCompareMethodUnspecified = 0,
  RDLCompareMethodBinary,
  RDLCompareMethodText,
};

// VB's VbStrConv values; the East Asian conversions are not made.
typedef NS_ENUM(NSInteger, RDLStrConvName) {
  RDLStrConvNone = 0,
  RDLStrConvUppercase = 1,
  RDLStrConvLowercase = 2,
  RDLStrConvProperCase = 3,
};

typedef NS_ENUM(NSInteger, RDLDateIntervalName) {
  RDLDateIntervalNameYear = 0,
  RDLDateIntervalNameQuarter = 1,
  RDLDateIntervalNameMonth = 2,
  RDLDateIntervalNameDayOfYear = 3,
  RDLDateIntervalNameDay = 4,
  RDLDateIntervalNameWeekOfYear = 5,
  RDLDateIntervalNameWeekday = 6,
  RDLDateIntervalNameHour = 7,
  RDLDateIntervalNameMinute = 8,
  RDLDateIntervalNameSecond = 9,
};

typedef NS_ENUM(NSInteger, RDLFirstDayOfWeekName) {
  RDLFirstDayOfWeekNameSystem = 0,
  RDLFirstDayOfWeekNameSunday = 1,
  RDLFirstDayOfWeekNameMonday = 2,
  RDLFirstDayOfWeekNameTuesday = 3,
  RDLFirstDayOfWeekNameWednesday = 4,
  RDLFirstDayOfWeekNameThursday = 5,
  RDLFirstDayOfWeekNameFriday = 6,
  RDLFirstDayOfWeekNameSaturday = 7,
};

typedef NS_ENUM(NSInteger, RDLFirstWeekOfYearName) {
  RDLFirstWeekOfYearNameSystem = 0,
  RDLFirstWeekOfYearNameJan1 = 1,
  RDLFirstWeekOfYearNameFirstFourDays = 2,
  RDLFirstWeekOfYearNameFirstFullWeek = 3,
};

static const NSInteger kRDLSecondsPerMinute = 60;
static const NSInteger kRDLMinutesPerHour = 60;
static const NSInteger kRDLCentury = 100;
static const int kRDLTriStateTrueValue = -1;
static const int kRDLTriStateFalseValue = 0;
static const int kRDLTriStateUseDefaultValue = -2;
static const int kRDLBinaryCompareValue = 0;
static const int kRDLTextCompareValue = 1;
// As .NET's calendar reads two digits: 0 to 29 are 2000 to 2029, 30 to 99 are 1930 to 1999.
static const NSInteger kRDLTwoDigitYearMax = 2029;

#pragma mark - Values

// An object rather than its number, so Round(2.5, 1) is still a count of digits.
@interface RDLMidpointRoundingValue : NSObject
+ (instancetype)valueWithMode:(RDLMidpointRounding)mode;
@property (nonatomic, readonly) RDLMidpointRounding mode;
@end

// As SSRS names it; a PDF is not interactive, an HTML page and the preview (SSRS renders it as RPL) are.
@interface RDLRenderFormatValue : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic) BOOL interactive;
@end

// The platform's patterns for the culture, in .NET's letters.
@interface RDLDateCulture : NSObject <NSCopying>
+ (instancetype)cultureForLocale:(NSLocale *)locale;
+ (instancetype)invariantCulture;
+ (instancetype)cultureForLocale:(NSLocale *)locale calendar:(RDLCalendar)kind;
@property (nonatomic, copy) NSString *shortDate, *longDate, *shortTime, *longTime, *monthDay, *yearMonth;
@property (nonatomic, copy) NSString *dateSeparator, *timeSeparator, *am, *pm;
@property (nonatomic, copy) NSArray<NSString *> *months, *standaloneMonths, *shortMonths, *days, *shortDays, *eras;
// nil for this machine's.
@property (nonatomic, strong) NSCalendar *calendar;
@property (nonatomic, assign) NSInteger yearOffset;
@end

#pragma mark - Between the parts

RDLKIT_EXPORT RDLConversionTarget RDLConversionTargetNamed(NSString *name, RDLConversionStyle *style);
RDLKIT_EXPORT id RDLConvertToBoolean(id value, RDLConversionStyle style);
RDLKIT_EXPORT id RDLConvert(id value, RDLConversionTarget target, RDLConversionStyle style);
RDLKIT_EXPORT NSDate *RDLDateFromText(NSString *text);
RDLKIT_EXPORT id RDLConvertToDate(id v);
RDLKIT_EXPORT id RDLWholePart(id v, BOOL towardZero);
RDLKIT_EXPORT id RDLAbsolute(id v);
RDLKIT_EXPORT id RDLDoubleOperand(id v);
RDLKIT_EXPORT double RDLLogarithm(double a, double base);
RDLKIT_EXPORT id RDLRound(id value, id second, id third);
RDLKIT_EXPORT id RDLMathWhole(id value, RDLWholeRounding rounding);
RDLKIT_EXPORT id RDLSign(id value);
RDLKIT_EXPORT id RDLExtreme(id left, id right, BOOL largest);
RDLKIT_EXPORT id RDLOfTwoDoubles(id left, id right, double (*function)(double, double));
RDLKIT_EXPORT RDLConversionTarget RDLConversionTargetOfFieldType(RDLFieldDataType type, RDLNumericType *carried);
RDLKIT_EXPORT NSString *RDLPadded(long long value, NSUInteger digits);
RDLKIT_EXPORT id RDLFormattedInCalendar(id value, NSString *format, NSString *language, RDLCalendar calendar);
RDLKIT_EXPORT id RDLFormatted(id value, NSString *format, NSString *language);
RDLKIT_EXPORT NSString *RDLDigitsOfNumeralVariant(NSInteger variant, NSString *numeralLanguage);
RDLKIT_EXPORT NSString *RDLWithDigits(NSString *text, NSString *digits);
RDLKIT_EXPORT id RDLVisualBasicNumberText(id value, RDLVisualBasicNumberStyle style, NSArray *options, NSString *language);
RDLKIT_EXPORT id RDLFormatDateTime(id value, id name, NSString *language);
RDLKIT_EXPORT id RDLVisualBasicFormat(id value, id style, NSString *language);
RDLKIT_EXPORT id RDLCompareMethodOfValue(id value, RDLCompareMethod *method);
RDLKIT_EXPORT NSStringCompareOptions RDLSearchOptions(RDLCompareMethod method);
RDLKIT_EXPORT id RDLIntegerArgument(id value, NSInteger fallback, NSInteger *out);
RDLKIT_EXPORT id RDLInStr(NSArray *vals);
RDLKIT_EXPORT id RDLInStrRev(NSArray *vals);
RDLKIT_EXPORT id RDLReplace(NSArray *vals);
RDLKIT_EXPORT NSDate *RDLTimeOnFirstDay(long long seconds);
RDLKIT_EXPORT id RDLClockValue(NSString *name, NSDate *moment);
RDLKIT_EXPORT RDLExprError *RDLInvalidArgument(NSString *name);
RDLKIT_EXPORT id RDLDateDiff(NSArray *vals, NSString *language);
RDLKIT_EXPORT id RDLDatePart(NSArray *vals, NSString *language);
RDLKIT_EXPORT id RDLDateAddition(NSArray *vals);
RDLKIT_EXPORT id RDLDayOrMonthName(BOOL month, NSArray *vals, NSString *language);
RDLKIT_EXPORT id RDLStaticMember(NSString *dotted, NSArray *vals, RDLEvalScope *scope);
RDLKIT_EXPORT id RDLCall(NSString *name, NSArray *vals, RDLEvalScope *scope);
RDLKIT_EXPORT id RDLArgumentAt(NSArray *vals, NSUInteger i);
RDLKIT_EXPORT id RDLMemberOfValue(id target, NSString *member, NSArray *vals, RDLEvalScope *scope);
