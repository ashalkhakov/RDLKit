/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What RDLReport.m's pieces -- RDLReportEnums.m, RDLStyle.m, RDLTablix.m,
// RDLReportItems.m -- share with each other and no one else.
#import "RDLReport.h"

// Every item under `items`, depth first: a rectangle's, a tablix's cells', a
// list's.
void RDLCollectNestedItems(NSArray<RDLItem *> *items, NSMutableArray *into);
