/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLUpgraderSupport.h"

// 2010 moved Body, Width and Page under a ReportSection; moved, not copied, so nothing is read twice.
void RDLMigrate2008To2010(NSXMLElement *root) {
  if (RDLKid(root, @"ReportSections") != nil)
    return;

  NSXMLElement *body = RDLKid(root, @"Body");
  NSXMLElement *width = RDLKid(root, @"Width");
  NSXMLElement *page = RDLKid(root, @"Page");
  NSXMLElement *header = RDLKid(root, @"PageHeader");
  NSXMLElement *footer = RDLKid(root, @"PageFooter");
  if (body == nil && width == nil && page == nil)
    return;

  // Columns and ColumnSpacing were the Body's in 2005; 2008 made them the Page's.
  NSXMLElement *columns = RDLKid(body, @"Columns");
  NSXMLElement *columnSpacing = RDLKid(body, @"ColumnSpacing");
  if ((header || footer || columns || columnSpacing) && page == nil)
    page = RDLNew(@"Page");
  else if (page)
    page = RDLTake(page);
  if (header)
    [page addChild:RDLTake(header)];
  if (footer)
    [page addChild:RDLTake(footer)];
  if (columns)
    [page addChild:RDLTake(columns)];
  if (columnSpacing)
    [page addChild:RDLTake(columnSpacing)];

  NSXMLElement *section = RDLNew(@"ReportSection");
  if (body)
    [section addChild:RDLTake(body)];
  if (width)
    [section addChild:RDLTake(width)];
  if (page)
    [section addChild:page];
  NSXMLElement *sections = RDLNew(@"ReportSections");
  [sections addChild:section];
  [root addChild:sections];
}
