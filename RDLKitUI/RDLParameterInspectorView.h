/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLParameter, RDLValue;

@interface RDLParameterInspectorView : NSView
@property (nonatomic, readonly, strong) RDLParameter *parameter;
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
- (void)showParameter:(RDLParameter *)parameter;
- (void)changed:(id)sender;
- (void)rename:(id)sender;
- (void)editDefaultValues:(id)sender;
- (void)editValidValues:(id)sender;
// `labels` in step with `values` (NSNull for none), set as one step.
- (void)setValidValues:(NSArray<RDLValue *> *)values labels:(NSArray *)labels;
@end
