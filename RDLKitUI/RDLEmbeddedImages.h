/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
#import "RDLKit.h"

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Those MS-RDL allows, in the order offered.
RDLKITUI_EXPORT NSArray<NSString *> *RDLImageMIMETypes(void);

// nil for one MS-RDL can't embed.
RDLKITUI_EXPORT NSString *RDLImageMIMETypeForExtension(NSString *extension);

// Named uniquely after the file. nil, with an error, if unreadable or not an embeddable picture.
RDLKITUI_EXPORT RDLEmbeddedImage *RDLEmbeddedImageFromFile(NSURL *url, NSArray<RDLEmbeddedImage *> *besides,
                                                             NSError **error);
