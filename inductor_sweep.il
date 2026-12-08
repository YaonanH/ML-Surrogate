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
    dbReplaceProp(indInst "width" "string" cadr(row))
    dbReplaceProp(indInst "din" "string" caddr(row))
    unless(dbSave(cv) error("Could not save layout.\n"))
    ; These actions come from the CIW log. The target model must occupy row 0 in this assistant.
    nrListItemRename(vemAsst_0->models 0 0 name)
    ; The confirmation dialog can be modal. Return to the GUI to accept it.
    indPrepared = list(n indInst)
    vemAsst_0->generatePorts->value = t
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

procedure(indInspectPortLayers()
  let((sel inst master xf shapes localPts parentPts box)

    sel = geGetSelSet()
    unless(length(sel) == 1
      error("Select exactly one inductor PCell instance.\n"))
    inst = car(sel)
    unless(inst~>objType == "inst"
      error("The selected object must be an instance.\n"))

    master = inst~>master
    xf = inst~>transform

    printf("\nInstance: %s   Master: %s/%s/%s\n"
      inst~>name master~>libName master~>cellName master~>viewName)
    printf("Instance transform: %L\n" xf)

    foreach(lpp list(list("QB" "pin") list("OUTLINE" "rf"))
      shapes = setof(fig master~>shapes fig~>lpp == lpp)
      printf("\nLayer/purpose: %L   Shape count: %d\n"
        lpp length(shapes))

      foreach(fig shapes
        box = fig~>bBox
        printf("  type=%s  localBBox=%L  parentBBox=%L\n"
          fig~>objType box dbTransformBBox(box xf))

        ; Lines and paths expose ordered points. Polygons expose vertices.
        ; For a rectangle, the bounding box already defines all four edges.
        when(member(fig~>objType '("line" "path" "polygon"))
          localPts = fig~>points
          parentPts = foreach(mapcar pt localPts dbTransformPoint(pt xf))
          printf("    localPoints  = %L\n" localPts)
          printf("    parentPoints = %L\n" parentPts)
        )

        ; A shape on a pin-purpose layer may also be a formal terminal pin.
        when(lpp == list("QB" "pin")
          printf("    terminal = %L\n" fig~>pin~>term~>name)
        )
      )
    )
    t
  )
)

procedure(indPortEdges(inst)
  let((master xf outlines outlineY matches box lower upper
       localA localB parentA parentB midpoint result)

    master = inst~>master
    xf = inst~>transform

    outlines = setof(s master~>shapes
      s~>objType == "rect" && s~>lpp == list("OUTLINE" "rf"))
    unless(length(outlines) == 1
      error("Expected one rectangular OUTLINE/rf shape.\n"))
    outlineY = yCoord(lowerLeft(car(outlines)~>bBox))

    foreach(name list("p1" "p2")
      matches = setof(s master~>shapes
        s~>objType == "rect" &&
        s~>lpp == list("QB" "pin") &&
        s~>pin~>term~>name == name)
      unless(length(matches) == 1
        error("Expected one QB/pin rectangle for %s.\n" name))

      box = car(matches)~>bBox
      lower = lowerLeft(box)
      upper = upperRight(box)

      ; This PCell puts both terminals on its local bottom boundary.
      unless(abs(yCoord(lower) - outlineY) < 1e-6
        error("%s no longer touches the local bottom outline.\n" name))

      localA = list(xCoord(lower) outlineY)
      localB = list(xCoord(upper) outlineY)
      parentA = dbTransformPoint(localA xf)
      parentB = dbTransformPoint(localB xf)
      midpoint = list(
        (xCoord(parentA) + xCoord(parentB)) / 2.0
        (yCoord(parentA) + yCoord(parentB)) / 2.0
      )

      printf("%s  edge=%L -> %L  midpoint=%L\n"
        name parentA parentB midpoint)
      result = cons(list(name parentA parentB midpoint) result)
    )
    reverse(result)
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
