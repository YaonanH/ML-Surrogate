; Inductor parameter sweep for Virtuoso IC23.x and EMX.
; Place this file in python_automation/ under the CIW working directory. Open the parent layout and the EM Assistant.
; load("python_automation/inductor_sweep.il")
; Select the inductor instance and run indBind(). Use the PCell's string format for dimensions.
; Run indPrepare(1), accept the displayed port replacement dialog, and inspect the new ports.
; Run indSubmit(1) to launch the prepared sample. Repeat after its geometry export completes.
; Run indCollect(n) after job n succeeds. Once all jobs succeed, run for(i 1 10 indCollect(i)).
; Use a working copy. Each submission saves the parent layout with that sample's geometry.

indSamples = '(
  ("01" "6u"  "100.93u") ("02" "7u"  "100.93u")
  ("03" "8u"  "100.93u") ("04" "9u"  "100.93u")
  ("05" "10u" "100.93u") ("06" "6u"  "110u")
  ("07" "7u"  "110u")    ("08" "8u"  "110u")
  ("09" "9u"  "110u")    ("10" "10u" "110u")
)
; Paths are relative to the CIW working directory. Use simple path names when editing these settings.
indWork = "virtuosoRF_work/ML_surrogate/Inductor/layout"
indDataset = "python_automation/dataset"
indCorner = "Nominal_FC"
unless(boundp('indRequested) indRequested = nil)

procedure(indRow(n)
  unless(integerp(n) && n >= 1 && n <= length(indSamples)
    error("Sample index must be between 1 and %d.\n" length(indSamples)))
  nth(n - 1 indSamples)
)

procedure(indName(row)
  sprintf(nil "ind_%s_w%s_din%s" car(row) cadr(row)
    buildString(parseString(caddr(row) ".") "p"))
)

; This path follows the model1 directory structure. Check the first renamed model's output path in its run log.
procedure(indSource(name)
  sprintf(nil "%s/%s/%s/%s_%s.s2p" indWork name indCorner name indCorner)
)

procedure(indBind()
  let((sel inst params)
    sel = geGetSelSet()
    unless(length(sel) == 1 error("Select exactly one inductor instance.\n"))
    inst = car(sel)
    unless(inst~>objType == "inst" error("Selection must be an instance.\n"))
    params = inst~>master~>parameters~>value
    foreach(key '("width" "din")
      unless(exists(p params p~>name == key && p~>valueType == "string")
        error("Missing string PCell parameter %s.\n" key)))
    indInst = inst
    printf("Bound %s in %s/%s/%s\n" inst~>name inst~>cellView~>libName
      inst~>cellView~>cellName inst~>cellView~>viewName)
  )
)

unless(boundp('indPrepared) indPrepared = nil)

; Pin dimensions in layout units (um). Use the central 60% of each terminal.
indPinFraction = 0.60
indPinInset = 0.8
indPinHeight = 0.5

procedure(indPinRect(cv termName)
  let((hits)
    hits = setof(f cv~>shapes
      f~>objType == "rect" && f~>lpp == list("QB" "pin") &&
      f~>pin~>term~>name == termName)
    unless(length(hits) == 1
      error("Expected one QB/pin rectangle for %s in %s.\n" termName cv~>cellName))
    car(hits)
  )
)

; Resolve both targets before editing. nil previews, t applies the same boxes.
procedure(indPlacePins(applyChanges)
  let((master outlines base plans box lo hi span margin y localBox dest fig)
    unless(boundp('indInst) && dbIsId(indInst) &&
           indInst~>cellView == geGetEditCellView()
      error("Bind the inductor in the active layout first.\n"))
    unless(indPinFraction > 0 && indPinFraction <= 1 &&
           indPinInset > 0 && indPinHeight > 0
      error("Check pin fraction, inset and height.\n"))
    master = indInst~>master
    outlines = setof(f master~>shapes
      f~>objType == "rect" && f~>lpp == list("OUTLINE" "rf"))
    unless(length(outlines) == 1 error("Expected one rectangular RF outline.\n"))
    base = yCoord(lowerLeft(car(outlines)~>bBox))
    foreach(pair '(("p1" "IN") ("p2" "OUT"))
      box = indPinRect(master car(pair))~>bBox
      lo = lowerLeft(box)
      hi = upperRight(box)
      unless(abs(yCoord(lo) - base) < 1e-6
        error("Terminal %s has moved off the local bottom edge.\n" car(pair)))
      span = xCoord(hi) - xCoord(lo)
      margin = span * (1.0 - indPinFraction) / 2.0
      y = base + indPinInset
      localBox = list(list(xCoord(lo) + margin y)
