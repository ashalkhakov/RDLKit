/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// Modal panel for an item's further style properties (text, calendar, digits, background); unset means unstated in the file.
@interface RDLStylePanel : NSObject

// YES when accepted.
+ (BOOL)runForItem:(RDLItem *)item context:(RDLEditingContext *)context;

// Built but not shown, for checks without a modal session.
+ (instancetype)panelForItem:(RDLItem *)item context:(RDLEditingContext *)context;

// NO, changing nothing, for an invalid length; nothing recorded when unchanged.
- (BOOL)apply;
@end
