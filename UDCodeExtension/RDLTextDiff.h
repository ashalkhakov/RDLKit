/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>

// One run of differing lines, replacing old's [offset, offset+length) with text.
@interface RDLTextChange : NSObject
@property(nonatomic, readonly) NSUInteger offset;
@property(nonatomic, readonly) NSUInteger length;
@property(nonatomic, readonly, copy) NSString *text;
@end

// Myers line diff: runs in order, offsets into old; empty when equal.
NSArray<RDLTextChange *> *RDLLineChanges(NSString *old, NSString *new);
