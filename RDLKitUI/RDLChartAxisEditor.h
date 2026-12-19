/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// Modal panel for a copy of a chart's axes (Report Builder's Axis Properties); OK applies as one undo step.
@interface RDLChartAxisEditor : NSObject

// YES when accepted.
+ (BOOL)runForChart:(RDLChart *)chart context:(RDLEditingContext *)context;

// Built but not shown, for checks without a modal session.
+ (instancetype)editorForChart:(RDLChart *)chart context:(RDLEditingContext *)context;

// The copy the panel edits.
@property (nonatomic, readonly, strong) RDLChart *chart;
// Category axis, value axis, then further value axes in the chart's order.
@property (nonatomic, readonly, copy) NSArray<RDLChartAxis *> *axes;
@property (nonatomic, readonly, strong) RDLChartAxis *shownAxis;

- (void)selectAxis:(id)sender;
- (void)editTitleExpression:(id)sender;

// NO when a typed value is invalid; nothing recorded when unchanged.
- (BOOL)apply;
@end
