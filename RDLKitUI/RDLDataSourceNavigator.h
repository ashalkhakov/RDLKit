/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLDataSource, RDLDataSourceNavigator;

@protocol RDLDataSourceNavigatorDelegate <NSObject>
- (void)dataSourceNavigator:(RDLDataSourceNavigator *)navigator
         didSelectDataSource:(RDLDataSource *)source;
@end

@interface RDLDataSourceNavigator : NSView
@property (nonatomic, weak) id<RDLDataSourceNavigatorDelegate> delegate;
@property (nonatomic, readonly, strong) RDLDataSource *selectedDataSource;
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
- (void)reload;
- (void)addDataSource:(id)sender;
- (void)removeDataSource:(id)sender;
@end
