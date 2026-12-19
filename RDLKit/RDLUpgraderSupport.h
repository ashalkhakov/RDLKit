/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// NSXML helpers and rules shared by the schema migrations; internal.
#import <Foundation/Foundation.h>
#import "RDLUpgrader.h"

/* Exported when built for Windows (its GNUmakefile), imported elsewhere. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

// Local names throughout: older documents carry their own namespace or none.
RDLKIT_EXPORT NSString *RDLLN(NSXMLNode *n);
RDLKIT_EXPORT NSArray<NSXMLElement *> *RDLElems(NSXMLElement *el);
RDLKIT_EXPORT NSXMLElement *RDLKid(NSXMLElement *el, NSString *name);
RDLKIT_EXPORT NSArray<NSXMLElement *> *RDLKids(NSXMLElement *el, NSString *name);
RDLKIT_EXPORT NSString *RDLTrimmed(NSXMLElement *el);
RDLKIT_EXPORT NSXMLElement *RDLNew(NSString *name);
RDLKIT_EXPORT NSXMLElement *RDLNewText(NSString *name, NSString *text);
RDLKIT_EXPORT NSXMLElement *RDLTake(NSXMLElement *el);
RDLKIT_EXPORT void RDLReplaceKid(NSXMLElement *parent, NSXMLElement *old, NSXMLElement *replacement);
RDLKIT_EXPORT BOOL RDLSaysTrue(NSXMLElement *el);
RDLKIT_EXPORT NSString *RDLSumExtent(NSArray<NSXMLElement *> *elements, NSString *name);
// Fills in a region's DataSetName when the report has exactly one dataset.
RDLKIT_EXPORT void RDLFillDataSetName(NSXMLElement *region, NSXMLElement *root);
RDLKIT_EXPORT NSXMLElement *RDLRootOf(NSXMLElement *el);

// Each takes the root <Report> in one grammar and leaves it in the next.
RDLKIT_EXPORT void RDLMigrate2003To2005(NSXMLElement *root);
RDLKIT_EXPORT void RDLMigrate2005To2008(NSXMLElement *root);
RDLKIT_EXPORT void RDLMigrate2008To2010(NSXMLElement *root);
RDLKIT_EXPORT void RDLMigrate2010To2016(NSXMLElement *root);

// Fixes what this kit used to write outside the schema; run once the document is in the current grammar.
RDLKIT_EXPORT void RDLRepairRDLKitOutput(NSXMLElement *root);
