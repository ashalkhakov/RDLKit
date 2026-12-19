/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
#import "RDLDataProvider.h"

// A selected array is flattened one level, so "$.Movie" and "$.Movie[*]" give the same rows.
@interface RDLJSONDataProvider : NSObject <RDLDataProvider>
@end
