/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Modal ordered-list editor (e.g. a custom palette); returns a new array so an edit is one undo step.
@interface RDLValueListEditor : NSObject

// nil if cancelled. `context` is what the expression editor offers.
+ (NSArray<RDLValue *> *)runForValues:(NSArray<RDLValue *> *)values
                                title:(NSString *)title
                              heading:(NSString *)heading
                              context:(RDLExpressionContext)context
                               report:(RDLReport *)report;

// `labels` in step with `values`, NSNull for none. NO if cancelled; else results come back through the last two.
+ (BOOL)runForValues:(NSArray<RDLValue *> *)values
              labels:(NSArray *)labels
               title:(NSString *)title
             heading:(NSString *)heading
             context:(RDLExpressionContext)context
              report:(RDLReport *)report
        editedValues:(NSArray<RDLValue *> **)editedValues
        editedLabels:(NSArray **)editedLabels;

// Built but not shown, for checks. `labels` nil for values alone.
+ (instancetype)editorForValues:(NSArray<RDLValue *> *)values
                          title:(NSString *)title
                        heading:(NSString *)heading
                        context:(RDLExpressionContext)context
                         report:(RDLReport *)report;
+ (instancetype)editorForValues:(NSArray<RDLValue *> *)values
                         labels:(NSArray *)labels
                          title:(NSString *)title
                        heading:(NSString *)heading
                        context:(RDLExpressionContext)context
                         report:(RDLReport *)report;

// Empty rows are dropped with their labels; labels nil for a list without them.
@property (nonatomic, readonly, copy) NSArray<RDLValue *> *values;
@property (nonatomic, readonly, copy) NSArray *labels;

// A value is added after the selected row.
- (void)addValue:(id)sender;
- (void)removeValue:(id)sender;
- (void)moveValueUp:(id)sender;
- (void)moveValueDown:(id)sender;
- (void)setText:(NSString *)text atRow:(NSUInteger)row;
- (void)setLabel:(NSString *)label atRow:(NSUInteger)row;
- (void)selectRow:(NSInteger)row;
@end

// Compared as written.
RDLKITUI_EXPORT BOOL RDLValueListsEqual(NSArray<RDLValue *> *a, NSArray<RDLValue *> *b);
