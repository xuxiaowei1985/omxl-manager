#!/usr/bin/env python3
"""Generate OmxlManager app icon"""
from Cocoa import NSImage, NSBitmapImageRep, NSColor, NSMakeRect
import objc

size = 1024
img = NSImage.alloc().initWithSize_((size, size))
img.lockFocus()

# Background: dark gradient
from Foundation import NSGradient
colors = [
    NSColor.colorWithRed_green_blue_alpha_(0.08, 0.08, 0.12, 1.0),
    NSColor.colorWithRed_green_blue_alpha_(0.15, 0.15, 0.22, 1.0),
]
grad = NSGradient.alloc().initWithColors_(colors)
grad.drawInRect_angle_(NSMakeRect(0, 0, size, size), -45)

# "OM" text
from AppKit import NSFont, NSString, NSMutableParagraphStyle, NSTextAlignment
font = NSFont.fontWithName_size_("SF Pro Display Bold", size * 0.35)
pstyle = NSMutableParagraphStyle.alloc().init()
pstyle.setAlignment_(1)  # center
attrs = {
    "NSFont": font,
    "NSColor": NSColor.colorWithRed_green_blue_alpha_(0.2, 0.8, 0.5, 1.0),
    "NSParagraphStyle": pstyle,
}
txt = "OM"
NSString.stringWithString_(txt).drawInRect_withAttributes_(
    NSMakeRect(0, size * 0.15, size, size * 0.7), attrs)

img.unlockFocus()

# Save as icns
rep = NSBitmapImageRep.alloc().initWithData_(img.TIFFRepresentation())
png = rep.representationUsingType_properties_(4, None)  # NSPNGFileType
png.writeToFile_atomically_("Resources/AppIcon.png", True)

print("Icon generated: Resources/AppIcon.png")
# Convert to icns
import subprocess, os
os.makedirs("Resources", exist_ok=True)
subprocess.run([
    "sips", "-s", "format", "icns",
    "Resources/AppIcon.png", "--out", "Resources/AppIcon.icns"
], check=True)
print("Icon generated: Resources/AppIcon.icns")
