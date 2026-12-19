/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>

/* Exported when built for Windows (its GNUmakefile), imported elsewhere. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

RDLKIT_EXPORT NSError *RDLDataError(NSInteger code, NSString *message);
// A scalar becomes a one-field row: a report can only bind to a named field.
RDLKIT_EXPORT NSArray *RDLRowsFromSelection(NSArray *selected);
