/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// The seam between the expression engine's front end and its evaluator and runtime library.
#import <Foundation/Foundation.h>
#import "RDLExpression.h"
#import "RDLValueBoxing.h"

// Exported where built for Windows, imported elsewhere.
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

RDLKIT_EXPORT NSString *RDLResolveRowKey(id row, NSString *key);
RDLKIT_EXPORT id RDLFetchRowKey(id row, NSString *resolved);
RDLKIT_EXPORT BOOL RDLAsBoolObj(id v, BOOL *out);
RDLKIT_EXPORT NSString *RDLStr(id v);
RDLKIT_EXPORT RDLNumber *RDLSingle(float v);
RDLKIT_EXPORT NSLocale *RDLPOSIXLocale(void);
typedef NS_OPTIONS(NSUInteger, RDLDateReading) {
  RDLDateReadingPlain = 0,
  RDLDateReadingBehavior10_4 = 1 << 0,
  RDLDateReadingStrict = 1 << 1,
};
// nil when not a date. The formatter is per-thread and never handed out, so nobody can reconfigure it.
RDLKIT_EXPORT NSDate *RDLDateInPOSIXPattern(NSString *text, NSString *pattern, RDLDateReading reading);
// Before the least used is evicted.
static const NSUInteger kRDLKeptPerThread = 4096;
RDLKIT_EXPORT NSDate *RDLDateLiteral(NSString *text);
RDLKIT_EXPORT RDLExprNode *RDLParse(NSString *src);
RDLKIT_EXPORT NSString *RDLPrint(RDLExprNode *a);
RDLKIT_EXPORT id RDLExec(RDLExprNode *ast, RDLEvalScope *scope);

@interface RDLTok : NSObject
// Identifier covers every name; function or Fields! head is decided later from the catalogue and the next token.
@property (nonatomic, assign) RDLExprTokenKind kind;
@property (nonatomic, copy) NSString *s;   // decoded (string escapes resolved)
// In the type VB gives it.
@property (nonatomic, strong) id value;
// Lossless: concatenating leading+text over the stream reproduces the source byte for byte.
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *leading;
// From 1.
@property (nonatomic, assign) NSUInteger line;
@end
RDLKIT_EXPORT NSArray *RDLLexCode(NSString *src);

// An expression inside a Code statement is a range of the module's tokens.
@interface RDLExpr (RDLCodeSupport)
+ (instancetype)expressionWithTokens:(NSArray *)tokens range:(NSRange)range;
@end

// For what VB writes without writing it: a Select's subject, a Case clause's comparison.
RDLKIT_EXPORT RDLTok *RDLCodeMakeToken(RDLExprTokenKind kind, NSString *text);

// Called by the runtime library back into the evaluator: a library function asks the same of a value that an operator does.
RDLKIT_EXPORT NSString *RDLStrInLocale(id v, NSLocale *locale);
RDLKIT_EXPORT BOOL RDLKeyEq(id a, id b);
RDLKIT_EXPORT NSDate *RDLAsDate(id v, NSDate *fallback);
RDLKIT_EXPORT NSArray *RDLRows(RDLEvalScope *scope, NSString *dsName);
RDLKIT_EXPORT BOOL RDLLike(NSString *value, NSString *pattern, BOOL ignoringCase, BOOL *valid);
RDLKIT_EXPORT NSComparisonResult RDLOrder(id a, id b);
RDLKIT_EXPORT RDLExprError *RDLNumberError(RDLNumberFailure failure);
RDLKIT_EXPORT BOOL RDLIsError(id v);
RDLKIT_EXPORT BOOL RDLIsIntegralType(RDLNumericType t);
RDLKIT_EXPORT BOOL RDLIsNumberValue(id v);
RDLKIT_EXPORT id RDLNumericOperand(id v);
RDLKIT_EXPORT id RDLArithmetic(RDLExprOperator op, id left, id right);
RDLKIT_EXPORT id RDLBooleanOperand(id v);
RDLKIT_EXPORT id RDLOperate(RDLExprOperator op, id a, id b);
RDLKIT_EXPORT id RDLDateInFormat(NSDate *date, NSString *format, NSLocale *locale);
RDLKIT_EXPORT NSString *RDLVisualBasicDateText(NSDate *date, NSLocale *locale);

// A row may be a dictionary or a KVC object; resolve the key once and fetch many times.
// Compiled instructions are kept on the node atomically: a report's nodes may be read from more than one thread.
@interface RDLExprNode ()
@property (atomic, strong) id compiledChunk;
@end

@interface RDLExprNode (RDLRowReading)
- (id)valueFromRow:(id)row key:(NSString *)key;
@end
