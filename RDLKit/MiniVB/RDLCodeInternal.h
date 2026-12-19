/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Shared by the Code reader's parts; internal.
#import <Foundation/Foundation.h>
#import "RDLExpression.h"

/* Exported when built for Windows (its GNUmakefile), imported elsewhere. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

typedef NS_ENUM(NSInteger, RDLCodeType) {
  RDLCodeTypeUnspecified = 0,  // Object, or no As at all
  // Converted as VB's C functions convert: CByte and so on.
  RDLCodeTypeByte,
  RDLCodeTypeSByte,
  RDLCodeTypeShort,
  RDLCodeTypeUShort,
  RDLCodeTypeInteger,
  RDLCodeTypeUInteger,
  RDLCodeTypeLong,
  RDLCodeTypeULong,
  RDLCodeTypeSingle,
  RDLCodeTypeDouble,
  RDLCodeTypeDecimal,
  RDLCodeTypeString,
  RDLCodeTypeBoolean,
  RDLCodeTypeDate,
};

typedef NS_ENUM(NSInteger, RDLCodeStatementKind) {
  RDLCodeStatementKindUnspecified = 0,
  RDLCodeStatementKindDim,
  RDLCodeStatementKindAssign,
  RDLCodeStatementKindReturn,
  RDLCodeStatementKindExit,
  RDLCodeStatementKindIf,
  RDLCodeStatementKindSelect,  // with its subject kept in a local
  RDLCodeStatementKindFor,
  RDLCodeStatementKindForEach,
  RDLCodeStatementKindLoop,    // While and Do
  RDLCodeStatementKindCall,
};

typedef NS_ENUM(NSInteger, RDLCodeFlow) {
  RDLCodeFlowUnspecified = 0,
  RDLCodeFlowReturn,           // Return, Exit Function, Exit Sub
  RDLCodeFlowExitFor,
  RDLCodeFlowExitLoop,         // Exit Do, Exit While
};

#pragma mark - The pieces a module is read into

@class RDLCodeStatement;

@interface RDLCodeDeclarator : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) RDLCodeType type;
@property (nonatomic, assign) BOOL typed;  // it said As
@property (nonatomic, strong) RDLExpr *initial;
@end

// condition is nil for Else.
@interface RDLCodeBranch : NSObject
@property (nonatomic, strong) RDLExpr *condition;
@property (nonatomic, copy) NSArray<RDLCodeStatement *> *body;
@end

@interface RDLCodeStatement : NSObject
@property (nonatomic, assign) RDLCodeStatementKind kind;
@property (nonatomic, assign) NSUInteger line;
// For a Select, the local its subject is kept in.
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) RDLCodeType type;
// A For's start, a For Each's collection, a Select's subject, a loop's condition (nil for none).
@property (nonatomic, strong) RDLExpr *expression;
@property (nonatomic, strong) RDLExpr *limit, *step;
@property (nonatomic, assign) RDLCodeFlow flow;
@property (nonatomic, copy) NSArray<RDLCodeDeclarator *> *declarators;
@property (nonatomic, copy) NSArray<RDLCodeBranch *> *branches;
@property (nonatomic, copy) NSArray<RDLCodeStatement *> *body;
@property (nonatomic, assign) BOOL until, conditionAtEnd;
@end

@interface RDLCodeFunction : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) BOOL isSub;
@property (nonatomic, assign) RDLCodeType returnType;
@property (nonatomic, copy) NSArray<RDLCodeDeclarator *> *parameters;
@property (nonatomic, assign) NSUInteger requiredParameters;
@property (nonatomic, copy) NSArray<RDLCodeStatement *> *body;
@end

#pragma mark - Reading the text

NSString *RDLCodeTrimmed(NSString *text);
NSString *RDLCodeAfter(NSString *text, NSString *phrase);
NSString *RDLCodeLeadingName(NSString *text);
NSUInteger RDLCodeFindCharacter(NSString *text, unichar wanted, NSUInteger from);
NSUInteger RDLCodeFindWord(NSString *text, NSString *word, NSUInteger from);
NSUInteger RDLCodeClosingBracket(NSString *text, NSUInteger open);
NSArray<NSString *> *RDLCodeSplitList(NSString *text);
NSString *RDLCodeWithoutComment(NSString *line);

RDLKIT_EXPORT RDLCodeType RDLCodeTypeNamed(NSString *name);
RDLKIT_EXPORT RDLCodeBranch *RDLCodeBranchOf(RDLExpr *condition, NSArray<RDLCodeStatement *> *body);
RDLKIT_EXPORT id RDLCodeConverted(id value, RDLCodeType type);
RDLKIT_EXPORT id RDLCodeStartingValue(RDLCodeType type);

@interface RDLCodeReader : NSObject
@property (nonatomic, strong) NSMutableArray<NSString *> *problems;
@property (nonatomic, strong) NSMutableDictionary<NSString *, RDLCodeFunction *> *functions;
@property (nonatomic, strong) NSMutableArray<RDLCodeDeclarator *> *variables;
- (instancetype)initWithSource:(NSString *)source;
- (void)read;
@end
