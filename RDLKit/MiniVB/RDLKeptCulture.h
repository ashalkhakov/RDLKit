/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
//
// The cultures a number or a date is written in, made once a thread and kept.
// Internal to the kit.
#import <Foundation/Foundation.h>

/* RDLKit's own: exported where it is built for Windows (its GNUmakefile),
   imported everywhere else, as FOUNDATION_EXPORT. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

// The culture `build` makes for `locale`, made once a thread and kept in the
// store named `store` under `locale` and `variant`, and handed out as a copy.
// The machine's own locale is kept apart from a plain one of the same
// identifier: it carries what System Settings overrides (separators, date
// formats), which a locale made from the identifier does not.
RDLKIT_EXPORT id RDLKeptCulture(NSString *store, NSLocale *locale, NSString *variant, id<NSCopying> (^build)(void));
