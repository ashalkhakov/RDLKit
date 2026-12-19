/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLDataSet, RDLField;

// A dataset field's settings in the inspector; the field table is in the centre.
@interface RDLFieldInspectorView : NSView
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
- (void)showField:(RDLField *)field ofDataSet:(RDLDataSet *)dataSet;
@property (nonatomic, readonly, strong) RDLField *field;
// Declared for checks.
- (void)changed:(id)sender;
// Rewrites the field as the other kind.
- (void)kindChanged:(id)sender;
@end
