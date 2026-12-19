/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>

// JSONPath over NSJSONSerialization graphs, written here because no maintained Objective-C implementation exists.
// Supports the mainstream common set: $ .name ['name'] [2] [-1] [*] .* slices [1:3:2] unions [0,2] ..name ..* and [?(@.p < 10 && @.q == 'x')].
// Script expressions and functions are reported, not silently mis-selected.
// Selections across object members come back in unspecified order (NSDictionary has none).

typedef NS_ENUM(NSInteger, RDLJSONPathStepKind) {
  RDLJSONPathStepKindUnspecified = 0,
  RDLJSONPathStepKindRoot,               // $
  RDLJSONPathStepKindChild,              // .name  ['name']
  RDLJSONPathStepKindIndex,              // [2]  [-1]
  RDLJSONPathStepKindWildcard,           // [*]  .*
  RDLJSONPathStepKindSlice,              // [1:3]  [:2]  [::2]
  RDLJSONPathStepKindUnion,              // [0,2]  ['a','b']
  RDLJSONPathStepKindDescendant,         // ..name
  RDLJSONPathStepKindDescendantWildcard, // ..*
  RDLJSONPathStepKindFilter,             // [?(…)]
};

typedef NS_ENUM(NSInteger, RDLJSONFilterKind) {
  RDLJSONFilterKindUnspecified = 0,
  RDLJSONFilterKindExists,  // @.isbn
  RDLJSONFilterKindCompare, // @.price < 10
  RDLJSONFilterKindAnd,
  RDLJSONFilterKindOr,
  RDLJSONFilterKindNot,
};

typedef NS_ENUM(NSInteger, RDLJSONFilterOperator) {
  RDLJSONFilterOperatorUnspecified = 0,
  RDLJSONFilterOperatorEqual,
  RDLJSONFilterOperatorNotEqual,
  RDLJSONFilterOperatorLess,
  RDLJSONFilterOperatorLessOrEqual,
  RDLJSONFilterOperatorGreater,
  RDLJSONFilterOperatorGreaterOrEqual,
};

@interface RDLJSONFilter : NSObject
@property (nonatomic, assign) RDLJSONFilterKind kind;
@property (nonatomic, assign) RDLJSONFilterOperator op;
// @[] is `@` itself, @[@"a", @"b"] is `@.a.b`.
@property (nonatomic, copy) NSArray<NSString *> *path;
// An NSNumber, an NSString, or NSNull.
@property (nonatomic, strong) id literal;
@property (nonatomic, strong) RDLJSONFilter *left, *right;
- (BOOL)matches:(id)node;
@end

@interface RDLJSONPathStep : NSObject
@property (nonatomic, assign) RDLJSONPathStepKind kind;
@property (nonatomic, copy) NSString *name;    // Child, Descendant
@property (nonatomic, assign) NSInteger index; // Index
// nil start or end means from the beginning / to the end.
@property (nonatomic, strong) NSNumber *sliceStart, *sliceEnd;
@property (nonatomic, assign) NSInteger sliceStep;
// NSNumbers for elements, NSStrings for members.
@property (nonatomic, copy) NSArray *members;
@property (nonatomic, strong) RDLJSONFilter *filter;
@end

@interface RDLJSONPath : NSObject
// nil, with `error` set, when the path does not parse.
+ (instancetype)pathWithString:(NSString *)path error:(NSError **)error;
@property (nonatomic, readonly, copy) NSArray<RDLJSONPathStep *> *steps;
@property (nonatomic, readonly, copy) NSString *source;
// Empty, not an error, when it selects nothing.
- (NSArray *)selectFrom:(id)root;
@end
