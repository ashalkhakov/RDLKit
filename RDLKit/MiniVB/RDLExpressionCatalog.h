/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>

/* Exported when built for Windows (its GNUmakefile), imported elsewhere. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

// What an expression's result must be coercible to where it sits.
typedef NS_ENUM(NSInteger, RDLExpressionContext) {
  RDLExpressionContextUnspecified = 0,
  RDLExpressionContextText,
  RDLExpressionContextColor,
  RDLExpressionContextLength,
  RDLExpressionContextNumber,
  RDLExpressionContextBoolean,
  RDLExpressionContextKeyword
};

RDLKIT_EXPORT NSString *RDLExpressionContextDescription(RDLExpressionContext context);

@class RDLFunctionCategory;

// A name a picker can insert: an evaluator function, or something a report offers such as a field.
@interface RDLFunctionInfo : NSObject
@property (nonatomic, copy) NSString *name;
// "Sum(expression)"
@property (nonatomic, copy) NSString *signature;
@property (nonatomic, copy) NSString *summary;
// Defaults to the name; a function's opens its bracket.
@property (nonatomic, copy) NSString *insertion;
// Weak: the category holds its functions.
@property (nonatomic, weak) RDLFunctionCategory *category;
@end

@interface RDLFunctionCategory : NSObject
// Sets each function's category.
+ (instancetype)categoryNamed:(NSString *)name
                   containing:(NSArray<RDLFunctionInfo *> *)functions;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSArray<RDLFunctionInfo *> *functions;
@end

@interface RDLExpressionCatalog : NSObject
// In no particular order; every one is a name the evaluator answers to.
+ (NSArray<RDLFunctionInfo *> *)functions;
// In the order a picker should show them.
+ (NSArray<RDLFunctionCategory *> *)categories;
// Case-insensitive, as the evaluator is.
+ (RDLFunctionInfo *)functionNamed:(NSString *)name;
+ (RDLFunctionCategory *)categoryNamed:(NSString *)name;
@end
