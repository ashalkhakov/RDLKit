/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Cultures for writing numbers and dates, made once a thread and kept.
#import <Foundation/Foundation.h>

// Exported where built for Windows, imported elsewhere.
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

// Handed out as a copy. The machine's locale is kept apart from a plain one of the same identifier: it carries System Settings overrides.
RDLKIT_EXPORT id RDLKeptCulture(NSString *store, NSLocale *locale, NSString *variant, id<NSCopying> (^build)(void));
