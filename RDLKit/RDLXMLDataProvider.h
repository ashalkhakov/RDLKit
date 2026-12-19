/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
#import "RDLDataProvider.h"

// Each selected element is a row; a child with children of its own stays as nested rows.
@interface RDLXMLDataProvider : NSObject <RDLDataProvider>
@end
