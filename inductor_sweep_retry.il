; Self-contained inductor sweep and nine-case recovery for Virtuoso IC23.x.
; Load this file when no previous timer chain is active. Loading does not submit jobs.
; Select the inductor and run indBind(). Start with two existing EM ports.
; First fresh retry: indPrepare(169), inspect ports, then indSubmit(169).
; After acknowledgement: indPrepareRetryList(cdr(indRetryCases))
; After all jobs finish: invalidCases = indCollectAll()
; Run only one timer chain at a time. Preparation saves the parent layout.

indRetryCases = '(169 177 185 186 194 202 208 252 254)
; Width varies fastest. Store dimensions as micron strings rounded to 0.01 um.
indSamples = let((rows caseNum widthStr dinStr)
  caseNum = 0
  for(d 0 15
    dinStr = sprintf(nil "%.2fu" (80.0 + 40.0 * d / 15.0))
    for(w 0 15
      widthStr = sprintf(nil "%.2fu" (6.0 + 4.0 * w / 15.0))
      caseNum = caseNum + 1
      rows = cons(list(if(member(caseNum indRetryCases) then sprintf(nil "grid90g%03d_retry1" caseNum) else sprintf(nil "grid90g%03d" caseNum)) widthStr dinStr) rows)
    )
  )
  reverse(rows)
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

procedure(indLegacyName(row)
  sprintf(nil "ind_%s_w%s_din%s" car(row) cadr(row)
    buildString(parseString(caddr(row) ".") "p"))
)

; Replace decimal points in both dimensions for model and file names.
procedure(indName(row)
  buildString(parseString(indLegacyName(row) ".") "p")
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
  let((row name oldName cv)
    row = indRow(n)
    oldName = indLegacyName(row)
    name = indName(row)
    unless(boundp('indInst) && dbIsId(indInst)
      error("Select the inductor and run indBind().\n"))
    cv = indInst~>cellView
    unless(cv == geGetEditCellView() && boundp('vemAsst_0)
      error("Activate the bound layout and its EM assistant.\n"))
    when(member(oldName indRequested) || isDir(strcat(indWork "/" oldName)) ||
         isFile(strcat(indDataset "/" oldName ".s2p")) ||
         member(name indRequested) || isDir(strcat(indWork "/" name)) ||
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

; Timer delays are in tenths of a second. Adjust independently if needed.
indPortDelay = 30
indSubmissionDelay = 30

procedure(indPrepareTimed(n lastCase)
  indRow(lastCase)
  when(n > lastCase error("Start index exceeds end index.\n"))
  indPrepare(n)
  hiRegTimer(sprintf(nil "indSubmitTimed(%d %d)" n lastCase) indPortDelay)
)

procedure(indSubmitTimed(n lastCase)
  indSubmit(n)
  when(n < lastCase
    hiRegTimer(sprintf(nil "indPrepareTimed(%d %d)" (n + 1) lastCase)
      indSubmissionDelay))
)

; Call after remote job n reports success. Its output file may appear while the solver is still writing.
; Stage a temporary copy, compare it byte for byte, then publish it with a hard link to protect existing archives.
procedure(indCollect(n)
  let((name oldName src dst cmd)
    name = indName(indRow(n))
    src = indSource(name)
    oldName = indLegacyName(indRow(n))
    unless(isFile(src)
      src = indSource(oldName)
      unless(isFile(src) src = strcat(indDataset "/" oldName ".s2p")))
    dst = strcat(indDataset "/" name ".s2p")
    ; A prior collection can outlive the solver work directory.
    unless(isFile(src)
      if(isFile(dst) then
        src = dst
      else
        error("Case %d: missing result for %s.\n" n name)))
    cmd = sprintf(nil strcat(
      "set -eu; mkdir -p '%s'; test -s '%s'; "
      "if test -e '%s'; then cmp '%s' '%s'; exit; fi; "
      "tmp=$(mktemp '%s/.inductor.XXXXXX'); "
      "trap 'rm -f -- \"$tmp\"' EXIT; "
      "cp '%s' \"$tmp\"; cmp '%s' \"$tmp\"; ln \"$tmp\" '%s'")
      indDataset src dst src dst indDataset src src dst)
    unless(system(cmd) == 0 error("Case %d: empty result, copy failure or archive mismatch: %s -> %s\n" n src dst))
    printf("Verified %s\n" dst)
    dst
  )
)

; Scan every case even when an individual collection raises an error.
; Return failed case indices in ascending order, or nil if all succeeded.
procedure(indCollectAll()
  let((failed)
    for(n 1 length(indSamples)
      unless(errset(indCollect(n) t)
        printf("Collection failed for case %d. Continuing.\n" n)
        failed = cons(n failed)))
    failed = reverse(failed)
    printf("Collected or already archived: %d of %d. Invalid indices: %L\n"
      (length(indSamples) - length(failed)) length(indSamples) failed)
    failed
  )
)
; Carry the remaining indices through timer callbacks in the given order.
procedure(indPrepareRetryList(cases)
  when(cases
    indPrepare(car(cases))
    hiRegTimer(sprintf(nil "indSubmitRetryList('%L)" cases) indPortDelay)
  )
)

procedure(indSubmitRetryList(cases)
  indSubmit(car(cases))
  when(cdr(cases)
    hiRegTimer(sprintf(nil "indPrepareRetryList('%L)" cdr(cases)) indSubmissionDelay)
  )
)
