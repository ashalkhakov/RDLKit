/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// Modal filter editor for datasets, data regions and groups; returns a new array so an edit is one undo step.
@interface RDLFilterEditor : NSObject

// nil if cancelled. `title` names what is filtered; `fields` are offered by name.
+ (NSArray<RDLFilter *> *)runForFilters:(NSArray<RDLFilter *> *)filters
                                  title:(NSString *)title
                                 fields:(NSArray<NSString *> *)fields
                                 report:(RDLReport *)report;

// Built but not shown, for checks.
+ (instancetype)editorForFilters:(NSArray<RDLFilter *> *)filters
                           title:(NSString *)title
                          fields:(NSArray<NSString *> *)fields
                          report:(RDLReport *)report;

// nil unless a plain "=Fields!X.Value"; otherwise the panel shows the expression.
+ (NSString *)fieldNameInExpression:(NSString *)source;

// nil unless a plain "=Parameters!X.Value". Both read the parsed expression.
+ (NSString *)parameterNameInExpression:(NSString *)source;

// The operator column holds an index into this list.
+ (NSArray<NSNumber *> *)operators;

@property (nonatomic, readonly, copy) NSArray<RDLFilter *> *filters;

- (void)addFilter:(id)sender;
- (void)removeFilter:(id)sender;
- (void)editExpression:(id)sender;
@end
