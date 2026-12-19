/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// Modal panel for the expressions passed to a subreport's parameters, evaluated where the Subreport sits.
@interface RDLSubreportParametersEditor : NSObject

// nil if cancelled; a fresh array, so applying is one undo step.
+ (NSArray<RDLSubreportParameter *> *)runForSubreport:(RDLSubreport *)subreport
                                             inReport:(RDLReport *)report;

// Built but not shown, for checks without a modal session.
+ (instancetype)editorForSubreport:(RDLSubreport *)subreport inReport:(RDLReport *)report;

@property (nonatomic, readonly, copy) NSArray<RDLSubreportParameter *> *parameters;

- (void)addParameter:(id)sender;
- (void)removeParameter:(id)sender;
- (void)editValueExpression:(id)sender;
@end
