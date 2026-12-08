; Inductor parameter sweep for Virtuoso IC23.x and EMX.
; Place this file in python_automation/ under the CIW working directory. Open the parent layout and the EM Assistant.
; load("python_automation/inductor_sweep.il")
; Select the inductor instance and run indBind(). Use the PCell's string format for dimensions.
; Run indPrepare(1), then inspect the new ports.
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
                      list(xCoord(hi) - margin y + indPinHeight))
      dest = dbTransformBBox(localBox indInst~>transform)
      fig = indPinRect(indInst~>cellView cadr(pair))
      plans = cons(list(fig dest) plans)
      printf("%s <- %s: parent bbox %L\n" cadr(pair) car(pair) dest)
    )
    when(applyChanges
      foreach(plan plans
        fig = car(plan)
        fig~>bBox = cadr(plan)))
    t
  )
)

procedure(indPrepare(n)
  let((row name cv)
    row = indRow(n)
    name = indName(row)
    unless(boundp('indInst) && dbIsId(indInst)
      error("Select the inductor and run indBind().\n"))
    cv = indInst~>cellView
    unless(cv == geGetEditCellView() && boundp('vemAsst_0)
      error("Activate the bound layout and its EM assistant.\n"))
    when(member(name indRequested) || isDir(strcat(indWork "/" name)) ||
         isFile(strcat(indDataset "/" name ".s2p"))
      error("Model name already requested or present: %s\n" name))
    indPrepared = nil
    dbReplaceProp(indInst "width" "string" cadr(row))
    dbReplaceProp(indInst "din" "string" caddr(row))
    indPlacePins(t)
    unless(dbSave(cv) error("Could not save layout.\n"))
    ; These actions come from the CIW log. The target model must occupy row 0 in this assistant.
    nrListItemRename(vemAsst_0->models 0 0 name)
    ; Start with two existing EM model ports. Row 0 shifts after removal.
    for(i 1 2
      vemAsst_0->portsTableRowsSelection->value = "0"
      vemAsst_0->removePorts->value = t
    )
    vemAsst_0->generatePorts->value = t
    indPrepared = list(n indInst)
  )
)

; Call once the assistant shows the regenerated ports for the prepared sample.
procedure(indSubmit(n)
  let((name)
    name = indName(indRow(n))
    unless(indPrepared && car(indPrepared) == n && cadr(indPrepared) == indInst
           && dbIsId(indInst) && geGetEditCellView() == indInst~>cellView
      error("Prepare this sample first in the active layout.\n"))
    indRequested = cons(name indRequested)
    indPrepared = nil
    printf("Requesting %s. Expected result: %s\n" name indSource(name))
    vemAsst_0->simulateWithEMX->value = t
  )
)

; Call after remote job n reports success. Its output file may appear while the solver is still writing.
; Stage a temporary copy, compare it byte for byte, then publish it with a hard link to protect existing archives.
procedure(indCollect(n)
  let((name src dst cmd)
    name = indName(indRow(n))
    src = indSource(name)
    dst = strcat(indDataset "/" name ".s2p")
    cmd = sprintf(nil strcat(
      "set -eu; mkdir -p '%s'; test -s '%s'; "
      "if test -e '%s'; then cmp '%s' '%s'; exit; fi; "
      "tmp=$(mktemp '%s/.inductor.XXXXXX'); "
      "trap 'rm -f -- \"$tmp\"' EXIT; "
      "cp '%s' \"$tmp\"; cmp '%s' \"$tmp\"; ln \"$tmp\" '%s'")
      indDataset src dst src dst indDataset src src dst)
    unless(system(cmd) == 0 error("Archive failed: %s -> %s\n" src dst))
    printf("Verified %s\n" dst)
    dst
  )
)

; Count matching lines in the active session log.
procedure(indSubmissionCount()
  let((port line count marker)
    count = 0
    ; Split the phrase so pasting this code does not create a matching log line.
    marker = strcat("emx job " "submitted")
    port = infile(hiGetLogFileName())
    unless(port
      error("Cannot read the active CIW log.\n")
    )
    while(gets(line port)
      when(rexMatchp(marker lowerCase(line))
        count = count + 1
      )
    )
    close(port)
    count
  )
)

; Check once per second. Stop on acknowledgement or timeout.
procedure(indWaitForSubmission(n baseline remaining)
  cond(
    ((indSubmissionCount() > baseline)
      printf("Case %d: submission acknowledged.\n" n))
    ((remaining <= 0)
      printf("Case %d: no acknowledgement seen. Check EMX status before retrying.\n" n))
    (t
      hiRegTimer(
        sprintf(nil "indWaitForSubmission(%d %d %d)" n baseline remaining-1)
        10
      ))
  )
)
