/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLDataSet, RDLField, RDLDatasetFieldsView;

@protocol RDLDatasetFieldsViewDelegate <NSObject>
// nil when the selection is cleared; the inspector goes back to the selected element.
- (void)datasetFieldsView:(RDLDatasetFieldsView *)view didSelectField:(RDLField *)field;
@end

// A dataset's settings and fields, as the Core Data model builder shows an entity; field settings go to the inspector.
@interface RDLDatasetFieldsView : NSView
@property (nonatomic, strong) RDLDataSet *dataSet;
@property (nonatomic, weak) id<RDLDatasetFieldsViewDelegate> delegate;
@property (nonatomic, readonly, strong) RDLField *selectedField;
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
- (void)reload;
- (void)addField:(id)sender;
- (void)addCalculatedField:(id)sender;
- (void)removeField:(id)sender;
- (void)renameDataSet:(id)sender;
- (void)editFilters:(id)sender;
- (void)sourceChanged:(id)sender;
- (void)loadData:(id)sender;
// Report Builder's words, shared with the inspector's Kind popup.
+ (NSString *)nameOfKindCalculated:(BOOL)calculated;
+ (NSString *)sourceOfField:(RDLField *)field;
@end
