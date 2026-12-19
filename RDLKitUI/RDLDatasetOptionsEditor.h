/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// Modal panel for a dataset's query parameters, query options and collation, edited on a scratch copy.
@interface RDLDatasetOptionsEditor : NSObject

// YES when accepted.
+ (BOOL)runForDataSet:(RDLDataSet *)dataSet context:(RDLEditingContext *)context;

// Built but not shown, for checks without a modal session.
+ (instancetype)editorForDataSet:(RDLDataSet *)dataSet context:(RDLEditingContext *)context;

// Holds options only.
@property (nonatomic, readonly, strong) RDLDataSet *options;

- (void)addParameter:(id)sender;
- (void)removeParameter:(id)sender;
- (void)selectRow:(NSInteger)row;
- (void)setName:(NSString *)name value:(NSString *)value type:(RDLParameterDataType)type atRow:(NSUInteger)row;

// NO, changing nothing, for a missing or duplicate parameter name or a non-integer timeout; nothing recorded when unchanged.
- (BOOL)apply;
@end
