/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Modal sort panel for any RDL sort (data region, group, details); returns a fresh array so applying is one undo step.
@interface RDLSortEditor : NSObject

// nil if cancelled. `title` names what is sorted; `fields` are offered by name.
+ (NSArray<RDLSortExpression *> *)runForSortExpressions:(NSArray<RDLSortExpression *> *)sorts
                                                  title:(NSString *)title
                                                 fields:(NSArray<NSString *> *)fields
                                                 report:(RDLReport *)report;

// Built but not shown, for checks without a modal session.
+ (instancetype)editorForSortExpressions:(NSArray<RDLSortExpression *> *)sorts
                                   title:(NSString *)title
                                  fields:(NSArray<NSString *> *)fields
                                  report:(RDLReport *)report;

// Rows with nothing to sort on are left out.
@property (nonatomic, readonly, copy) NSArray<RDLSortExpression *> *sortExpressions;

- (void)addSort:(id)sender;
- (void)removeSort:(id)sender;
- (void)moveSortUp:(id)sender;
- (void)moveSortDown:(id)sender;
- (void)editExpression:(id)sender;
@end

// Lets a caller skip recording an edit that changes nothing.
RDLKITUI_EXPORT BOOL RDLSortExpressionsEqual(NSArray<RDLSortExpression *> *a, NSArray<RDLSortExpression *> *b);
