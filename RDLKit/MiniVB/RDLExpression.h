#import <Foundation/Foundation.h>
#import "RDLNumber.h"

// Exported where built for Windows, imported elsewhere.
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif
@class RDLReport;
@class RDLDataSet;
@class RDLParameterValues;
@class RDLDataBinder;
@class RDLCodeFrame;

// A row may be an NSDictionary (keys matched case-insensitively, as RDL matches field names) or any KVC object; a missing key reads as nil rather than raising.
RDLKIT_EXPORT id RDLRowValue(id row, NSString *key);

// Default is the culture's own.
typedef NS_ENUM(NSInteger, RDLCalendar) {
  RDLCalendarUnspecified = 0,
  RDLCalendarDefault,
  RDLCalendarGregorian,
  RDLCalendarGregorianArabic,
  RDLCalendarGregorianMiddleEastFrench,
  RDLCalendarGregorianTransliteratedEnglish,
  RDLCalendarGregorianTransliteratedFrench,
  RDLCalendarGregorianUSEnglish,
  RDLCalendarHebrew,
  RDLCalendarHijri,
  RDLCalendarJapanese,
  RDLCalendarKorean,
  RDLCalendarTaiwan,
  RDLCalendarThaiBuddhist,
};

// The preview is what SSRS's viewer renders as RPL; Unspecified is taken as the preview.
typedef NS_ENUM(NSInteger, RDLRenderFormat) {
  RDLRenderFormatUnspecified = 0,
  RDLRenderFormatPDF,
  RDLRenderFormatHTML,
  RDLRenderFormatPreview,
  RDLRenderFormatZPL,
};

// Records reads of page-varying globals (PageNumber, TotalPages, their Overall forms, PageName); layout lays a tablix out once for all its pages only when none were read.
@interface RDLPageGlobalReads : NSObject
@property (nonatomic, assign) BOOL happened;
@end

@interface RDLEvalScope : NSObject
@property (nonatomic, strong) RDLReport *report;
@property (nonatomic, strong) id row;
@property (nonatomic, strong) RDLDataSet *dataSet;
@property (nonatomic, copy) NSArray *groupRows;
// Row groups and, in a crosstab cell, column groups: what Sum(x, "ColumnGroup") sums over.
@property (nonatomic, copy) NSDictionary<NSString *, NSArray *> *groupRowsByName;
// nil outside a tablix cell, where a data region reads its whole dataset.
@property (nonatomic, copy) NSArray *nestedRegionRows;
// What ReportItems!Name.Value reads; the page header and footer are placed after the body so they can see it.
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *reportItemValues;
// [text, that instance's rows], per tablix per page; nil outside a tablix.
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSArray *> *shownDuplicates;
// The report's and, within a group, that instance's and its enclosing groups'.
@property (nonatomic, copy) NSDictionary<NSString *, id> *variableValues;
@property (nonatomic, strong) id previousRow;
// From 1, within the innermost scope; 0 means the layout engine has not said.
@property (nonatomic, assign) NSInteger rowNumber;
// From 1, in shown order, within the whole data region; 0 where the layout engine has not said.
@property (nonatomic, assign) NSInteger regionRowNumber;
// Outermost first: the dataset name, then each group's name.
@property (nonatomic, copy) NSArray<NSString *> *activeScopes;
// 0 at the top; -1 when not in a recursive hierarchy.
@property (nonatomic, assign) NSInteger recursionLevel;
// nil outside a recursive hierarchy.
@property (nonatomic, copy) NSArray *recursiveRows;
@property (nonatomic, assign) NSInteger pageNumber;
@property (nonatomic, assign) NSInteger totalPages;
@property (nonatomic, assign) NSInteger overallPageNumber; // 0 = same as pageNumber
@property (nonatomic, assign) NSInteger overallTotalPages; // 0 = same as totalPages
@property (nonatomic, copy) NSString *pageName; // Globals!PageName
// nil when nobody is listening. Shared, not copied, by derived scopes.
@property (nonatomic, strong) RDLPageGlobalReads *pageGlobalReads;
@property (nonatomic, strong) NSDate *executionTime;
@property (nonatomic, copy) NSDictionary<NSString *, id> *paramValues; // NSString or NSArray (MultiValue)
// Worked out from paramValues when first read if not set; setting paramValues resets it.
@property (nonatomic, strong) RDLParameterValues *parameterValues;
// nil means the account this process runs as.
@property (nonatomic, copy) NSString *userID;
// nil reads only an absolute path.
@property (nonatomic, strong) RDLDataBinder *documentBinder;
@property (nonatomic, assign) RDLRenderFormat renderFormat;
// The report's Language or an item's override; what Format() and formatted values use.
@property (nonatomic, copy) NSString *language;
// What User!Language answers; the machine's own when nothing says otherwise.
@property (nonatomic, copy) NSString *userLanguage;
// Inside the report's code, so an aggregate evaluating over other rows still sees the call's locals. nil elsewhere.
@property (nonatomic, strong) RDLCodeFrame *codeFrame;

// A shallow copy: layout's accumulated state (placed text box values, hidden duplicates) is shared, so a page header read after the body sees what the body wrote.
- (instancetype)scopeBy:(void (^)(RDLEvalScope *scope))change;
@end

// For a Foundation number, the type RDLNumber would read it as.
RDLKIT_EXPORT RDLNumericType RDLNumericTypeOfValue(id value);

// Or an RDLExprError where VB's conversion function would throw.
RDLKIT_EXPORT id RDLValueConvertedTo(id value, RDLConversionTarget target);
// As VB's CBool, or an RDLExprError where it would throw; what a condition is taken as.
RDLKIT_EXPORT id RDLValueConvertedToBoolean(id value);
// Case-sensitive as expressions compare, or ignoring case as dataset filters do by default. NO for a pattern VB refuses.
RDLKIT_EXPORT BOOL RDLTextMatchesLikePattern(NSString *text, NSString *pattern, BOOL ignoringCase);

// Where VB would throw; reads as #Error, as in SSRS, and propagates through operators and functions.
@interface RDLExprError : NSObject
+ (instancetype)errorWithMessage:(NSString *)message;
@property (nonatomic, readonly, copy) NSString *message;
@end

// Text such as "1,000" counts as a number; anything else is 0.
RDLKIT_EXPORT double RDLValueAsNumber(id value);
RDLKIT_EXPORT NSString *RDLValueAsText(id value);
RDLKIT_EXPORT BOOL RDLValueAsBoolean(id value);

typedef NS_ENUM(NSInteger, RDLExprNodeKind) {
  RDLExprNodeKindLiteral = 0, // `value`
  RDLExprNodeKindField,       // Fields!Name.Property -- `name`, `prop`
  RDLExprNodeKindParameter,   // Parameters!Name.Property
  RDLExprNodeKindGlobal,      // Globals!Name
  RDLExprNodeKindUser,        // User!Name
  RDLExprNodeKindReportItem,  // ReportItems!Name.Value -- another textbox's value
  RDLExprNodeKindVariable,    // Variables!Name.Value -- a report or group variable
  RDLExprNodeKindIdentifier,  // a bare name -- `name`
  RDLExprNodeKindOperator,    // `op`, `args`
  RDLExprNodeKindCall,        // a function -- `name`, `args`
  // `name` the whole dotted name, e.g. Math.Sqrt, Code.Fn, Instance.Method.
  RDLExprNodeKindMember,
  // `name` the member, `args[0]` the value it is read from, the rest its arguments.
  RDLExprNodeKindMethod,
};

typedef NS_ENUM(NSInteger, RDLExprOperator) {
  RDLExprOperatorNone = 0,
  // Arithmetic
  RDLExprOperatorAdd,
  RDLExprOperatorSubtract,
  RDLExprOperatorMultiply,
  RDLExprOperatorDivide,
  RDLExprOperatorIntegerDivide, // the backslash operator
  RDLExprOperatorModulo,        // Mod, and the % some writers use
  RDLExprOperatorPower,         // ^
  RDLExprOperatorNegate,        // unary -
  // Text
  RDLExprOperatorConcat, // &
  // Comparison
  RDLExprOperatorEqual,
  RDLExprOperatorNotEqual,
  RDLExprOperatorLess,
  RDLExprOperatorGreater,
  RDLExprOperatorLessOrEqual,
  RDLExprOperatorGreaterOrEqual,
  RDLExprOperatorLike,
  RDLExprOperatorIs,
  RDLExprOperatorIsNot,
  // Logic
  RDLExprOperatorAnd,
  RDLExprOperatorOr,
  RDLExprOperatorXor,
  RDLExprOperatorNot,
  RDLExprOperatorAndAlso,
  RDLExprOperatorOrElse,
};

// As written in an expression, for diagnostics.
RDLKIT_EXPORT NSString *RDLStringFromExprOperator(RDLExprOperator op);

// Published so tools such as RDLChecker can walk expressions without running them.
@interface RDLExprNode : NSObject
@property (nonatomic, assign) RDLExprNodeKind kind;
@property (nonatomic, assign) RDLExprOperator op;
@property (nonatomic, strong) id value;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *prop;
@property (nonatomic, strong) NSMutableArray<RDLExprNode *> *args;
@end

typedef NS_ENUM(NSInteger, RDLExprTokenKind) {
  RDLExprTokenKindUnspecified = 0,
  // Whitespace and comments between tokens.
  RDLExprTokenKindTrivia,
  RDLExprTokenKindNumber,
  RDLExprTokenKindString,
  // As listed by RDLExpressionCatalog.
  RDLExprTokenKindFunction,
  // Fields!, Parameters!, Globals!, ReportItems! and the name after it.
  RDLExprTokenKindReference,
  RDLExprTokenKindIdentifier,
  RDLExprTokenKindOperator,
  RDLExprTokenKindPunctuation,
  RDLExprTokenKindInvalid,
  // Only the Code element meets these; an expression is one line.
  RDLExprTokenKindNewline
};

// Trivia is a token too, so tokens tile the source exactly.
@interface RDLExprToken : NSObject
@property (nonatomic, assign) NSRange range;
@property (nonatomic, assign) RDLExprTokenKind kind;
@property (nonatomic, copy) NSString *text;
// From 1; always 1 for an expression.
@property (nonatomic, assign) NSUInteger line;
@end

// nil when not a date. Fixed formats in the POSIX locale, ISO first: yyyy-MM-dd, yyyy-MM-dd'T'HH:mm:ss, yyyy-MM-dd HH:mm:ss, MM/dd/yyyy, d MMM yyyy, MMM d, yyyy.
RDLKIT_EXPORT NSDate *RDLDateFromValue(id value);

typedef NS_ENUM(NSInteger, RDLExprCompleteness) {
  RDLExprCompletenessWhole = 0,
  // The tree is a prefix of what was written: `=IIf(a % 2 = 0, "x")` becomes an IIf of one argument.
  RDLExprCompletenessLeftovers,
  // `=1 +`, or `=Sum(Fields!A.Value`.
  RDLExprCompletenessMissing,
};

// Expressions are lossless: -source reproduces the input byte for byte, so saving never rewrites a user's spacing, parentheses or casing.
@interface RDLExpr : NSObject
// nil when `source` does not begin with "=".
+ (instancetype)expressionWithSource:(NSString *)source;
+ (BOOL)isExpressionSource:(NSString *)source;
// Byte for byte, rebuilt from the tree.
@property (nonatomic, readonly, copy) NSString *source;
- (id)evaluateInScope:(RDLEvalScope *)scope;
- (NSString *)evaluateTextInScope:(RDLEvalScope *)scope;
// nil when the source did not parse.
@property (nonatomic, readonly, strong) RDLExprNode *root;
// The tree is still what the kit evaluates, so an incomplete expression silently does less; RDLChecker reports these.
@property (nonatomic, readonly) BOOL parsedCompletely;
@property (nonatomic, readonly) RDLExprCompleteness completeness;
// Covers the source end to end, whitespace included; a source without a leading "=" is one run of trivia.
+ (NSArray<RDLExprToken *> *)tokensForSource:(NSString *)source;
// No leading "=", and line breaks are tokens of their own.
+ (NSArray<RDLExprToken *> *)codeTokensForSource:(NSString *)source;
// Spacing, case and comments are kept; text in strings and names that only start the same are not references. nil when nothing refers to that name.
- (NSString *)sourceRenamingReferenceIn:(NSString *)collection from:(NSString *)name to:(NSString *)newName;
@end

// MS-RDL tells literal from expression by a leading "="; this decides once, at parse time.
// Style properties use RDLStyleExpressions instead, as their constants are typed.
@interface RDLValue : NSObject
// nil when `source` is nil or empty.
+ (instancetype)valueWithSource:(NSString *)source;
+ (instancetype)literal:(NSString *)text;
+ (instancetype)expression:(RDLExpr *)expression;
@property (nonatomic, readonly) BOOL isExpression;
@property (nonatomic, readonly, copy) NSString *literal;      // nil when it is an expression
@property (nonatomic, readonly, strong) RDLExpr *expression;  // nil when it is a literal
@property (nonatomic, readonly, copy) NSString *source;
- (id)evaluateInScope:(RDLEvalScope *)scope;
- (NSString *)evaluateTextInScope:(RDLEvalScope *)scope;
// "true"/"1" and anything an expression yields that reads as true.
- (BOOL)evaluateBoolInScope:(RDLEvalScope *)scope;
// Equal when both are literals or both expressions, with the same source.
- (BOOL)isEqual:(id)other;
@end

@interface RDLValue (RDLFieldReferences)
+ (NSString *)referenceToField:(NSString *)field;
// nil when `field` is empty.
+ (NSString *)sourceReadingField:(NSString *)field;
+ (instancetype)valueReadingField:(NSString *)field;
// With a scope: =First(Fields!Name.Value, "Scope").
+ (NSString *)sourceAggregating:(NSString *)function field:(NSString *)field;
+ (NSString *)sourceAggregating:(NSString *)function field:(NSString *)field scope:(NSString *)scope;
+ (instancetype)valueAggregating:(NSString *)function field:(NSString *)field;
// nil unless the whole is Fields!Name.Value or one function of it. A literal is read as if it had its "=".
@property (nonatomic, readonly, copy) NSString *fieldRead;
// "Sum" when the whole is one function of a field.
@property (nonatomic, readonly, copy) NSString *aggregateFunction;
// For a source not yet made a value.
+ (NSString *)fieldReadBySource:(NSString *)source;
// As Report Builder's design surface shows it: a literal as itself, [Field], [@Parameter],
// [&Global], [Sum(Field)], and any other expression as «Expr».
@property (nonatomic, readonly, copy) NSString *placeholder;
@end

// Asks the object, since GNUstep has no CFBooleanGetTypeID and the runtimes disagree on a boolean's class.
RDLKIT_EXPORT BOOL RDLNumberIsBoolean(id value);

RDLKIT_EXPORT NSLocale *RDLLocaleForLanguage(NSString *language);
// As RDL writes it ("en-US"); the fallback Language and the default User!Language.
RDLKIT_EXPORT NSString *RDLHostLanguage(void);
// An empty code is known: it means the machine's own.
RDLKIT_EXPORT BOOL RDLLanguageIsKnown(NSString *language);

// A NumeralLanguage left unset is the Language.
@interface RDLTextFormatting : NSObject
@property (nonatomic, copy) NSString *format;
@property (nonatomic, copy) NSString *language;
@property (nonatomic, assign) RDLCalendar calendar;
@property (nonatomic, copy) NSString *numeralLanguage;
// 1 to 7; 0 is unset, which is 1.
@property (nonatomic, assign) NSInteger numeralVariant;
@end

@interface RDLExpression : NSObject
+ (id)evaluate:(NSString *)expr scope:(RDLEvalScope *)scope;
+ (NSString *)evaluateText:(NSString *)expr scope:(RDLEvalScope *)scope;
+ (NSString *)formatValue:(id)value format:(NSString *)format;
+ (NSString *)formatValue:(id)value formatting:(RDLTextFormatting *)formatting;
// `language` nil or empty means the machine's own locale, the fallback RDL describes.
+ (NSString *)formatValue:(id)value
                   format:(NSString *)format
                 language:(NSString *)language;
// Compact S-expression of the parsed AST; empty if not an `=` expression.
+ (NSString *)translationOf:(NSString *)expr;
@end
