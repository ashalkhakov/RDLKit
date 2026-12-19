#!/bin/bash
# Fails on macOS-only framework imports, which compile on a Mac but break the GNUstep build.
set -euo pipefail
if grep -rn "CoreGraphics\|<Cocoa/Cocoa.h>\|QuartzCore" \
     --include="*.h" --include="*.m" RDLKit RDLKitUI RDLDesigner RDLGen Examples/ReportHost Scripts/installcheck RDLKitTests RDLDesignerTests RDLDesignerUITests; then
  echo "check-imports: a macOS-only framework is imported; GNUstep has no such header"
  exit 1
fi
echo "check-imports: no macOS-only imports"
