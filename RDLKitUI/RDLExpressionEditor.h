/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// Modal expression editor: coloured source, insertable items and live diagnostics.
@interface RDLExpressionEditor : NSObject
// nil if cancelled. `source` may be a literal.
+ (NSString *)runForSource:(NSString *)source
                   context:(RDLExpressionContext)context
                    report:(RDLReport *)report;

// dataSetName: what fields are checked against; nil for the report's only dataset.
+ (NSString *)runForSource:(NSString *)source
                   context:(RDLExpressionContext)context
                    report:(RDLReport *)report
               dataSetName:(NSString *)dataSetName;

// Built but not shown, for checks.
+ (instancetype)editorForSource:(NSString *)source
                        context:(RDLExpressionContext)context
                         report:(RDLReport *)report;
+ (instancetype)editorForSource:(NSString *)source
                        context:(RDLExpressionContext)context
                         report:(RDLReport *)report
                    dataSetName:(NSString *)dataSetName;
@property (nonatomic, readonly, copy) NSArray<RDLDiagnostic *> *diagnostics;
@property (nonatomic, readonly, copy) NSString *status;
@property (nonatomic, readonly, copy) NSString *source;
// Exposed so checks can change the text other than by typing.
@property (nonatomic, readonly, strong) NSTextStorage *sourceStorage;
- (void)insert:(id)sender;
- (void)selectCategoryNamed:(NSString *)name;
- (NSArray<NSString *> *)categoryNames;
@end
