/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
@class RDLReport;
@class RDLParameter;
@class RDLRenderEnvironment;
@class RDLDataSet;
@class RDLEvalScope;

// Binds a dataset for the parameters worked out so far, before valid values or a default are read from it.
@protocol RDLDataSetPreparing <NSObject>
- (void)prepareDataSet:(RDLDataSet *)dataSet scope:(RDLEvalScope *)scope;
@end

// Where a report server would refuse to render.
typedef NS_ENUM(NSInteger, RDLParameterProblem) {
  RDLParameterProblemUnspecified = 0,
  // No value given, and no default and not Nullable.
  RDLParameterProblemMissingValue,
  // Nothing, for a parameter that is not Nullable.
  RDLParameterProblemNull,
  // "", for a String parameter that does not AllowBlank.
  RDLParameterProblemBlank,
  RDLParameterProblemWrongType,
  RDLParameterProblemNotValid,
  // Given to a parameter with no Prompt, which nobody may give a value.
  RDLParameterProblemReadOnly,
};

@interface RDLParameterChoice : NSObject
// nil for Nothing.
@property (nonatomic, strong, readonly) id value;
@property (nonatomic, copy, readonly) NSString *label;
@end

@interface RDLParameterValue : NSObject
@property (nonatomic, strong, readonly) RDLParameter *parameter;
// In the parameter's type, nil for Nothing, an NSArray for MultiValue; a value of the wrong type is an RDLExprError.
@property (nonatomic, strong, readonly) id value;
// One per value; NSNull where there is none.
@property (nonatomic, copy, readonly) NSArray *labels;
// nil when any value is accepted, or when their dataset has no rows.
@property (nonatomic, copy, readonly) NSArray<RDLParameterChoice *> *validValues;
@property (nonatomic, assign, readonly) BOOL defaulted;
@property (nonatomic, assign, readonly) RDLParameterProblem problem;
// nil when there is none.
@property (nonatomic, readonly) NSString *problemDescription;
@end

// Worked out as a report server does: in declared order, each reading those before it, so valid values cascade.
@interface RDLParameterValues : NSObject
// `supplied` by name: typed text, a typed value, an NSArray for MultiValue, or NSNull for Nothing. nil `environment` is this machine's.
- (instancetype)initWithReport:(RDLReport *)report
                      supplied:(NSDictionary<NSString *, id> *)supplied
                   environment:(RDLRenderEnvironment *)environment;
- (instancetype)initWithReport:(RDLReport *)report
                      supplied:(NSDictionary<NSString *, id> *)supplied
                   environment:(RDLRenderEnvironment *)environment
                      preparer:(id<RDLDataSetPreparing>)preparer;
@property (nonatomic, copy, readonly) NSArray<RDLParameterValue *> *values;
// Case-insensitive, as RDL matches names.
- (RDLParameterValue *)valueNamed:(NSString *)name;
// In declared order.
@property (nonatomic, copy, readonly) NSArray<RDLParameterValue *> *problems;
@end
