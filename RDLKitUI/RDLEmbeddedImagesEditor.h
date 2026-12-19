/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

@class RDLEditingContext;

// Modal editor for the report's embedded images; OK applies images and renames as one undo step.
@interface RDLEmbeddedImagesEditor : NSObject

// YES when accepted.
+ (BOOL)runWithContext:(RDLEditingContext *)context;

// Built but not shown, for checks.
+ (instancetype)editorWithContext:(RDLEditingContext *)context;

@property (nonatomic, readonly, copy) NSArray<RDLEmbeddedImage *> *images;

- (BOOL)importFromURL:(NSURL *)url error:(NSError **)error;
- (void)setName:(NSString *)name atRow:(NSUInteger)row;
- (void)selectRow:(NSInteger)row;
- (void)removeImage:(id)sender;

// NO, changing nothing, for an invalid or duplicate name, which the panel reports.
- (BOOL)apply;
@end
