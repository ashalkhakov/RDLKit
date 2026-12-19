/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLDataSet, RDLDatasetNavigator;

@protocol RDLDatasetNavigatorDelegate <NSObject>
// nil when the selection is cleared.
- (void)datasetNavigator:(RDLDatasetNavigator *)navigator
        didSelectDataSet:(RDLDataSet *)dataSet;
@optional
// A dataset needs a data source; the window asks the person and the data-source navigator makes it.
- (void)datasetNavigatorNeedsDataSource:(RDLDatasetNavigator *)navigator;
@end

@interface RDLDatasetNavigator : NSView
@property (nonatomic, weak) id<RDLDatasetNavigatorDelegate> delegate;
@property (nonatomic, readonly, strong) RDLDataSet *selectedDataSet;
// NO while the report has no data source.
@property (nonatomic, readonly) BOOL canAddDataSet;
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
- (void)reload;
- (void)addDataSet:(id)sender;
- (void)removeDataSet:(id)sender;
@end
