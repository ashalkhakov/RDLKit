/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// Modal panel editing a copy of a chart's series (Report Builder's Series Properties); OK applies as one undo step.
@interface RDLChartSeriesEditor : NSObject

// YES when accepted.
+ (BOOL)runForChart:(RDLChart *)chart context:(RDLEditingContext *)context;

// Built but not shown, for checks without a modal session.
+ (instancetype)editorForChart:(RDLChart *)chart context:(RDLEditingContext *)context;

// The copy the panel edits.
@property (nonatomic, readonly, strong) RDLChart *chart;
@property (nonatomic, readonly, strong) RDLChartSeries *shownSeries;

// NO, staying put, when what was typed for the current series can't be kept.
- (BOOL)showSeriesAtIndex:(NSUInteger)index;

- (void)addSeries:(id)sender;
- (void)removeSeries:(id)sender;
- (void)moveSeriesUp:(id)sender;
- (void)moveSeriesDown:(id)sender;
- (void)typeChanged:(id)sender;
- (void)editLabelExpression:(id)sender;

// NO, changing nothing, for a missing or duplicate name or a bad size; nothing recorded when unchanged.
- (BOOL)apply;
@end
