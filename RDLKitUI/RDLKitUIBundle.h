/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// The bundle holding RDLKitUI's XIBs: the framework on macOS; on GNUstep the installed resource bundle, else the class bundle, $RDLKITUI_RESOURCES or the main bundle.
RDLKITUI_EXPORT NSBundle *RDLKitUIBundle(void);

// Compiled on macOS, the XIB itself on GNUstep.
RDLKITUI_EXPORT NSString *RDLKitUINibPath(NSString *name);
