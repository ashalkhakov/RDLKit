/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
//
// A library that sends a message as it is loaded, as one an application links
// beside RDLKit may (Scripts/installcheck.sh). The runtime then needs every
// class loaded so far to have its superclass.
#import <Foundation/Foundation.h>

@interface LoadsEarly : NSObject
@end

@implementation LoadsEarly
+ (void)load {
  (void)[[NSObject alloc] init];
}
@end
