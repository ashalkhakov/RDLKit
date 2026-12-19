/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>

@class RDLEditingContext, RDLDataSource;

// One data source as a kind and its questions; the connect string is shown, not edited.
@interface RDLDataSourceView : NSView
@property (nonatomic, strong) RDLDataSource *dataSource;
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
- (void)reload;
- (void)changed:(id)sender;
- (void)rename:(id)sender;
@end
