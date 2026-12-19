/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
@class RDLReport;
@class RDLDataBinder;
@class RDLParameterValues;
@class RDLRenderEnvironment;

// Evaluates parameters and binds the datasets that read them, each just before the parameter whose values come from it, so one choice narrows the next list.
@interface RDLDataEvaluation : NSObject
- (instancetype)initWithReport:(RDLReport *)report binder:(RDLDataBinder *)binder;
// `supplied` and `environment` are as RDLParameterValues takes them.
- (RDLParameterValues *)evaluateWithParameters:(NSDictionary<NSString *, id> *)supplied
                                   environment:(RDLRenderEnvironment *)environment;
@property (nonatomic, readonly, copy) NSArray<NSString *> *notes;
@end
