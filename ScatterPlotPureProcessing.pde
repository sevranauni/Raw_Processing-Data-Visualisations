import java.util.LinkedHashMap;
import java.util.ArrayList;
import java.util.Arrays;

// =====================================================
// PURE PROCESSING SCATTER PLOT DEMO
// - CSV-driven
// - Interactive legend
// - Hover tooltip
// - Selection + analysis panel
// - Zoom / pan
// - Average lines
// - Theme + palette switching
// - FPS overlay
// =====================================================

// ---------------------------
// CSV SETTINGS
// ---------------------------
// Change these to match your CSV header names if needed.
String CSV_FILE     = "gapminder_scatter.csv";
String COL_LABEL    = "Country";
String COL_X        = "GDPPerCapita";
String COL_Y        = "LifeExpectancy";
String COL_SIZE     = "PopulationMillions";
String COL_GROUP    = "Continent";

// ---------------------------
// DATA
// ---------------------------
Table table;

String[] labels = new String[0];
String[] groups = new String[0];
float[] xValues = new float[0];
float[] yValues = new float[0];
float[] sizeValues = new float[0];

String[] uniqueGroups = new String[0];
boolean[] groupVisible = new boolean[0];

// ---------------------------
// UI / LAYOUT
// ---------------------------
String chartTitle = "Gapminder-Style Scatter Plot";
String xLabel = "GDP per Capita";
String yLabel = "Life Expectancy";
String sizeLabel = "Population";

int marginLeft = 90;
int marginRight = 40;
int marginTop = 70;
int marginBottom = 90;
int detailsPanelWidth = 260;

boolean showGrid = true;
boolean showHelpOverlay = true;
boolean showStatusOverlay = true;
boolean showDetailsPanel = true;
boolean showAverageLines = true;
boolean showPointLabels = false;
boolean showLegend = true;
boolean legendInteractive = true;
boolean selectionEnabled = true;
boolean animationEnabled = true;
boolean showFPS = true;

int animationDurationMs = 1000;
int animationStartMs = -1;

// ---------------------------
// PLOT BEHAVIOR
// ---------------------------
boolean useNiceAxis = true;
boolean useBubbleSizes = true;
float pointSizeMin = 8;
float pointSizeMax = 26;
float zoomFactor = 1.0;
float panX = 0.0;
float panY = 0.0;

// initial snapshot
float initialZoomFactor = 1.0;
float initialPanX = 0.0;
float initialPanY = 0.0;
boolean initialShowAverageLines = true;
boolean initialShowPointLabels = false;
boolean initialShowHelpOverlay = true;
boolean initialShowStatusOverlay = true;
boolean initialShowDetailsPanel = true;

// selection / hover
int hoverIndex = -1;
int selectedIndex = -1;

// cached screen geometry
float[] pointScreenX = new float[0];
float[] pointScreenY = new float[0];
float[] pointScreenR = new float[0];
boolean geometryValid = false;

// legend geometry
int legendBoxX, legendBoxY, legendBoxW, legendBoxH;
int[] legendRowY;
int legendRowH = 18;
boolean legendGeometryValid = false;

// ---------------------------
// THEME / COLORS
// ---------------------------
int THEME_LIGHT = 0;
int THEME_DARK = 1;
int themeMode = THEME_LIGHT;

String paletteName = "default";
boolean customColorsActive = false;

int backgroundColor;
int axisColor;
int gridColor;
int textColor;
int tooltipFill;
int tooltipStroke;
int averageLineColor;
int detailsPanelFill;
int detailsPanelStroke;
int statusOverlayFill;
int statusOverlayStroke;
int helpOverlayFill;
int helpOverlayStroke;
int selectionStroke;

int[] palette;

LinkedHashMap<String, Integer> customGroupColorMap = new LinkedHashMap<String, Integer>();

PFont uiFont;

// ---------------------------
// SCALE HELPER
// ---------------------------
class NiceScale {
  float niceMin;
  float niceMax;
  float tickSpacing;
  int tickCount;
}

// =====================================================
// SETUP / DRAW
// =====================================================

void settings() {
  size(1365, 836, P2D);
  smooth(4);
}

void setup() {
  surface.setTitle("Pure Processing Scatter Plot");
  uiFont = createFont("Arial", 12);
  textFont(uiFont);

  applyTheme();

  table = loadTable(CSV_FILE, "header");
  if (table == null) {
    println("Could not load " + CSV_FILE);
    exit();
  }

  loadDataFromTable(table, COL_LABEL, COL_X, COL_Y, COL_SIZE, COL_GROUP);
  captureInitialState();
  restartAnimation();
}

void draw() {
  applyTheme();
  background(backgroundColor);

  updateHover();

  int panelW = showDetailsPanel ? detailsPanelWidth : 0;
  int plotX = marginLeft;
  int plotY = marginTop;
  int plotW = width - marginLeft - marginRight - panelW;
  int plotH = height - marginTop - marginBottom;

  if (labels.length == 0) {
    drawMessage("No scatter data set.", 0, 0);
    drawFPSOverlay();
    return;
  }

  float dataMinX = getVisibleMin(xValues);
  float dataMaxX = getVisibleMax(xValues);
  float dataMinY = getVisibleMin(yValues);
  float dataMaxY = getVisibleMax(yValues);

  if (Float.isNaN(dataMinX) || Float.isNaN(dataMaxX) || Float.isNaN(dataMinY) || Float.isNaN(dataMaxY)) {
    drawMessage("All groups hidden.", 0, 0);
    drawTitles(0, 0, width, height, panelW);

    if (showLegend) drawLegend(plotX + plotW - 10, plotY + 10);
    if (showDetailsPanel) drawDetailsPanel(width - panelW + 10, plotY, panelW - 20, plotH);
    if (showStatusOverlay) drawStatusOverlay(plotX, plotY);
    if (showHelpOverlay) drawHelpOverlay(plotX, plotY + 76, plotW);
    drawFPSOverlay();
    return;
  }

  float[] zoomedX = applyZoomAndPan(dataMinX, dataMaxX, panX, zoomFactor);
  float[] zoomedY = applyZoomAndPan(dataMinY, dataMaxY, panY, zoomFactor);

  NiceScale xScale = computeScale(zoomedX[0], zoomedX[1], 5);
  NiceScale yScale = computeScale(zoomedY[0], zoomedY[1], 5);

  if (showGrid) {
    drawGridAndTicks(plotX, plotY, plotW, plotH, xScale, yScale);
  } else {
    drawAxesOnly(plotX, plotY, plotW, plotH);
    drawTicks(plotX, plotY, plotW, plotH, xScale, yScale);
  }

  float avgX = getVisibleAverage(xValues);
  float avgY = getVisibleAverage(yValues);

  if (showAverageLines && !Float.isNaN(avgX) && !Float.isNaN(avgY)) {
    float sx = valueToScreenX(avgX, xScale.niceMin, xScale.niceMax, plotX, plotW);
    float sy = valueToScreenY(avgY, yScale.niceMin, yScale.niceMax, plotY, plotH);

    stroke(averageLineColor);
    strokeWeight(1.2);
    line(sx, plotY, sx, plotY + plotH);
    line(plotX, sy, plotX + plotW, sy);

    noStroke();
    fill(averageLineColor);
    textAlign(LEFT, BOTTOM);
    textSize(12);
    text("Avg X", sx + 4, plotY + 14);

    textAlign(RIGHT, BOTTOM);
    text("Avg Y", plotX + plotW - 4, sy - 3);
  }

  computePointGeometry(plotX, plotY, plotW, plotH, xScale.niceMin, xScale.niceMax, yScale.niceMin, yScale.niceMax);

  float anim = 1.0;
  if (animationEnabled && animationDurationMs > 0) {
    if (animationStartMs < 0) animationStartMs = millis();
    float t = (millis() - animationStartMs) / float(animationDurationMs);
    t = constrain(t, 0, 1);
    anim = easeOutCubic(t);
  }

  for (int i = 0; i < labels.length; i++) {
    if (!isPointVisible(i)) continue;

    int fillColor = resolveGroupColor(groups[i], getGroupIndex(groups[i]));
    if (i == selectedIndex) {
      fillColor = lighten(fillColor, 35);
    } else if (i == hoverIndex) {
      fillColor = lighten(fillColor, 18);
    }

    float r = pointScreenR[i] * anim;
    float px = pointScreenX[i];
    float py = pointScreenY[i];

    noStroke();
    fill(fillColor);
    ellipse(px, py, r, r);

    stroke(i == selectedIndex ? selectionStroke : axisColor);
    strokeWeight(i == selectedIndex ? 2 : 1);
    noFill();
    ellipse(px, py, r, r);

    if (showPointLabels) {
      noStroke();
      fill(textColor);
      textAlign(LEFT, BOTTOM);
      textSize(11);
      text(labels[i], px + r * 0.5 + 3, py - 3);
    }
  }

  drawTitles(0, 0, width, height, panelW);
  if (showLegend) drawLegend(plotX + plotW - 10, plotY + 10);
  if (showDetailsPanel) drawDetailsPanel(width - panelW + 10, plotY, panelW - 20, plotH);
  if (showStatusOverlay) drawStatusOverlay(plotX, plotY);
  if (showHelpOverlay) drawHelpOverlay(plotX, plotY + 76, plotW);

  if (hoverIndex >= 0 && hoverIndex < labels.length) {
    drawTooltip(buildTooltipText(hoverIndex), mouseX, mouseY);
  }

  drawFPSOverlay();
}

// =====================================================
// DATA LOADING
// =====================================================

void loadDataFromTable(Table t, String labelCol, String xCol, String yCol, String sizeCol, String groupCol) {
  ArrayList<String> labelList = new ArrayList<String>();
  ArrayList<Float> xList = new ArrayList<Float>();
  ArrayList<Float> yList = new ArrayList<Float>();
  ArrayList<Float> sizeList = new ArrayList<Float>();
  ArrayList<String> groupList = new ArrayList<String>();

  for (TableRow row : t.rows()) {
    String label = safeString(row.getString(labelCol));
    Float xv = parseFloatSafe(row.getString(xCol));
    Float yv = parseFloatSafe(row.getString(yCol));
    Float sv = (sizeCol != null && sizeCol.length() > 0) ? parseFloatSafe(row.getString(sizeCol)) : 1.0;
    String group = (groupCol != null && groupCol.length() > 0) ? safeString(row.getString(groupCol)) : "Default";

    if (xv == null || yv == null) continue;
    if (sv == null) sv = 1.0;
    if (group.length() == 0) group = "Default";

    labelList.add(label);
    xList.add(xv);
    yList.add(yv);
    sizeList.add(sv);
    groupList.add(group);
  }

  int n = labelList.size();
  labels = new String[n];
  xValues = new float[n];
  yValues = new float[n];
  sizeValues = new float[n];
  groups = new String[n];

  for (int i = 0; i < n; i++) {
    labels[i] = labelList.get(i);
    xValues[i] = xList.get(i);
    yValues[i] = yList.get(i);
    sizeValues[i] = sizeList.get(i);
    groups[i] = groupList.get(i);
  }

  rebuildGroups();
  invalidateGeometry();
  clearSelection();
}

void rebuildGroups() {
  LinkedHashMap<String, Integer> map = new LinkedHashMap<String, Integer>();
  for (int i = 0; i < groups.length; i++) {
    if (!map.containsKey(groups[i])) {
      map.put(groups[i], map.size());
    }
  }

  uniqueGroups = new String[map.size()];
  for (String key : map.keySet()) {
    uniqueGroups[map.get(key)] = key;
  }

  groupVisible = new boolean[uniqueGroups.length];
  Arrays.fill(groupVisible, true);
}

// =====================================================
// INTERACTION
// =====================================================

void mousePressed() {
  if (legendInteractive && showLegend && legendGeometryValid) {
    if (mouseX >= legendBoxX && mouseX <= legendBoxX + legendBoxW &&
        mouseY >= legendBoxY && mouseY <= legendBoxY + legendBoxH) {

      for (int i = 0; i < uniqueGroups.length; i++) {
        int yc = legendRowY[i];
        int yTop = yc - legendRowH / 2;
        int yBot = yc + legendRowH / 2;

        if (mouseY >= yTop && mouseY <= yBot) {
          groupVisible[i] = !groupVisible[i];
          if (!anyGroupVisible()) groupVisible[i] = true;
          if (selectedIndex >= 0 && !isPointVisible(selectedIndex)) clearSelection();
          invalidateGeometry();
          restartAnimation();
          return;
        }
      }
    }
  }

  if (!selectionEnabled || !geometryValid) return;

  for (int i = 0; i < pointScreenX.length; i++) {
    if (!isPointVisible(i)) continue;

    float dx = mouseX - pointScreenX[i];
    float dy = mouseY - pointScreenY[i];
    float rr = pointScreenR[i] * 0.5;

    if (dx * dx + dy * dy <= rr * rr) {
      selectedIndex = i;
      return;
    }
  }

  clearSelection();
}

void keyPressed() {
  if (key == 'x' || key == 'X') {
    resetToInitialView();
    return;
  }

  if (key == 's' || key == 'S') {
    showAllGroups();
    return;
  }

  if (key == 'c' || key == 'C') {
    clearSelection();
    return;
  }

  if (key == 'r' || key == 'R') {
    restartAnimation();
    return;
  }

  if (key == 'h' || key == 'H') {
    showHelpOverlay = !showHelpOverlay;
    return;
  }

  if (key == 'o' || key == 'O') {
    showStatusOverlay = !showStatusOverlay;
    return;
  }

  if (key == 'p' || key == 'P') {
    showDetailsPanel = !showDetailsPanel;
    return;
  }

  if (key == 'i' || key == 'I') {
    showPointLabels = !showPointLabels;
    return;
  }

  if (key == 'a' || key == 'A') {
    showAverageLines = !showAverageLines;
    return;
  }

  if (key == 'g' || key == 'G') {
    showGrid = !showGrid;
    return;
  }

  if (key == '+' || key == '=') {
    zoomFactor *= 1.15;
    invalidateGeometry();
    return;
  }

  if (key == '-' || key == '_') {
    zoomFactor /= 1.15;
    zoomFactor = max(0.5, zoomFactor);
    invalidateGeometry();
    return;
  }

  if (key == 'm' || key == 'M') {
    themeMode = (themeMode == THEME_DARK) ? THEME_LIGHT : THEME_DARK;
    applyTheme();
    return;
  }

  if (key == 'b' || key == 'B') {
    paletteName = "colorblind";
    restartAnimation();
    return;
  }

  if (key == 'l' || key == 'L') {
    paletteName = "pastel";
    restartAnimation();
    return;
  }

  if (key == 'k' || key == 'K') {
    paletteName = "highcontrast";
    restartAnimation();
    return;
  }

  if (key == 'u' || key == 'U') {
    paletteName = "default";
    restartAnimation();
    return;
  }

  if (key == 'y' || key == 'Y') {
    toggleCustomColors();
    restartAnimation();
    return;
  }

  if (key == 'f' || key == 'F') {
    showFPS = !showFPS;
    return;
  }

  if (keyCode == LEFT) {
    panX -= 0.08 / zoomFactor;
    invalidateGeometry();
    return;
  }

  if (keyCode == RIGHT) {
    panX += 0.08 / zoomFactor;
    invalidateGeometry();
    return;
  }

  if (keyCode == UP) {
    panY += 0.08 / zoomFactor;
    invalidateGeometry();
    return;
  }

  if (keyCode == DOWN) {
    panY -= 0.08 / zoomFactor;
    invalidateGeometry();
    return;
  }
}

void updateHover() {
  if (!geometryValid || pointScreenX == null) {
    hoverIndex = -1;
    return;
  }

  hoverIndex = -1;
  for (int i = 0; i < pointScreenX.length; i++) {
    if (!isPointVisible(i)) continue;

    float dx = mouseX - pointScreenX[i];
    float dy = mouseY - pointScreenY[i];
    float rr = pointScreenR[i] * 0.5;

    if (dx * dx + dy * dy <= rr * rr) {
      hoverIndex = i;
      return;
    }
  }
}

// =====================================================
// DRAW HELPERS
// =====================================================

void drawGridAndTicks(float plotX, float plotY, float plotW, float plotH, NiceScale xScale, NiceScale yScale) {
  stroke(gridColor);
  strokeWeight(1);

  for (int i = 0; i < xScale.tickCount; i++) {
    float value = xScale.niceMin + i * xScale.tickSpacing;
    float sx = valueToScreenX(value, xScale.niceMin, xScale.niceMax, plotX, plotW);
    line(sx, plotY, sx, plotY + plotH);
  }

  for (int i = 0; i < yScale.tickCount; i++) {
    float value = yScale.niceMin + i * yScale.tickSpacing;
    float sy = valueToScreenY(value, yScale.niceMin, yScale.niceMax, plotY, plotH);
    line(plotX, sy, plotX + plotW, sy);
  }

  drawAxesOnly(plotX, plotY, plotW, plotH);
  drawTicks(plotX, plotY, plotW, plotH, xScale, yScale);
}

void drawAxesOnly(float plotX, float plotY, float plotW, float plotH) {
  stroke(axisColor);
  strokeWeight(1.2);
  line(plotX, plotY, plotX, plotY + plotH);
  line(plotX, plotY + plotH, plotX + plotW, plotY + plotH);
}

void drawTicks(float plotX, float plotY, float plotW, float plotH, NiceScale xScale, NiceScale yScale) {
  noStroke();
  fill(textColor);
  textSize(12);

  textAlign(CENTER, TOP);
  for (int i = 0; i < xScale.tickCount; i++) {
    float value = xScale.niceMin + i * xScale.tickSpacing;
    float sx = valueToScreenX(value, xScale.niceMin, xScale.niceMax, plotX, plotW);
    text(formatTick(value), sx, plotY + plotH + 8);
  }

  textAlign(RIGHT, CENTER);
  for (int i = 0; i < yScale.tickCount; i++) {
    float value = yScale.niceMin + i * yScale.tickSpacing;
    float sy = valueToScreenY(value, yScale.niceMin, yScale.niceMax, plotY, plotH);
    text(formatTick(value), plotX - 8, sy);
  }
}

void drawTitles(int x, int y, int w, int h, int panelW) {
  float centerX = x + (w - panelW) * 0.5;

  if (chartTitle.length() > 0) {
    fill(textColor);
    textSize(28);
    textAlign(CENTER, CENTER);
    text(chartTitle, centerX, y + marginTop * 0.5);
  }

  if (xLabel.length() > 0) {
    fill(textColor);
    textSize(16);
    textAlign(CENTER, CENTER);
    text(xLabel, centerX, y + h - marginBottom * 0.5);
  }

  if (yLabel.length() > 0) {
    fill(textColor);
    pushMatrix();
    translate(x + marginLeft * 0.45, y + h * 0.5);
    rotate(-HALF_PI);
    textAlign(CENTER, CENTER);
    textSize(16);
    text(yLabel, 0, 0);
    popMatrix();
  }
}

void drawLegend(int rightX, int topY) {
  textAlign(LEFT, CENTER);
  textSize(12);

  int box = 12;
  int gap = 8;
  int lineH = legendRowH;

  float maxW = 0;
  for (int i = 0; i < uniqueGroups.length; i++) {
    maxW = max(maxW, textWidth(uniqueGroups[i]));
  }

  int bw = round(maxW) + box + gap + 16;
  int bh = uniqueGroups.length * lineH + 12;

  int bx = rightX - bw;
  int by = topY;

  legendBoxX = bx;
  legendBoxY = by;
  legendBoxW = bw;
  legendBoxH = bh;

  if (legendRowY == null || legendRowY.length != uniqueGroups.length) {
    legendRowY = new int[uniqueGroups.length];
  }

  noStroke();
  fill(backgroundColor);
  rect(bx, by, bw, bh);

  stroke(axisColor);
  strokeWeight(1);
  noFill();
  rect(bx, by, bw, bh);

  for (int j = 0; j < uniqueGroups.length; j++) {
    int yy = by + 10 + j * lineH + 6;
    legendRowY[j] = yy;

    int fillCol = resolveGroupColor(uniqueGroups[j], j);
    boolean vis = groupVisible[j];
    int swatchFill = vis ? fillCol : (themeMode == THEME_DARK ? color(85) : color(204));

    noStroke();
    fill(swatchFill);
    rect(bx + 8, yy - box / 2, box, box);

    stroke(axisColor);
    strokeWeight(1);
    noFill();
    rect(bx + 8, yy - box / 2, box, box);

    noStroke();
    fill(vis ? textColor : (themeMode == THEME_DARK ? color(170) : color(119)));
    text(uniqueGroups[j], bx + 8 + box + gap, yy);
  }

  legendGeometryValid = true;
}

void drawDetailsPanel(int x, int y, int w, int h) {
  noStroke();
  fill(detailsPanelFill);
  rect(x, y, w, h);

  stroke(detailsPanelStroke);
  strokeWeight(1);
  noFill();
  rect(x, y, w, h);

  int tx = x + 12;
  int ty = y + 14;
  int lineH = 18;

  noStroke();
  fill(textColor);
  textAlign(LEFT, TOP);

  textSize(14);
  text("Analysis", tx, ty);
  ty += 28;

  textSize(12);

  if (selectedIndex >= 0) {
    text("Label:", tx, ty); ty += lineH;
    text(labels[selectedIndex], tx, ty); ty += lineH + 4;

    text("Group:", tx, ty); ty += lineH;
    text(groups[selectedIndex], tx, ty); ty += lineH + 4;

    text("X:", tx, ty); ty += lineH;
    text(formatTick(xValues[selectedIndex]), tx, ty); ty += lineH + 4;

    text("Y:", tx, ty); ty += lineH;
    text(formatTick(yValues[selectedIndex]), tx, ty); ty += lineH + 4;

    if (sizeLabel != null && sizeLabel.length() > 0) {
      text(sizeLabel + ":", tx, ty); ty += lineH;
      text(formatTick(sizeValues[selectedIndex]), tx, ty); ty += lineH + 10;
    }
  } else {
    text("No point selected.", tx, ty);
    ty += lineH + 10;
  }

  text("Visible data", tx, ty); ty += 24;
  text("Visible points: " + getVisiblePointCount(), tx, ty); ty += 16;
  text("Visible groups: " + getVisibleGroupCount() + " / " + uniqueGroups.length, tx, ty); ty += 16;
  text("Zoom: " + nf(zoomFactor, 0, 2) + "x", tx, ty); ty += 16;

  float avgX = getVisibleAverage(xValues);
  float avgY = getVisibleAverage(yValues);
  if (!Float.isNaN(avgX) && !Float.isNaN(avgY)) {
    text("Avg X: " + formatTick(avgX), tx, ty); ty += 16;
    text("Avg Y: " + formatTick(avgY), tx, ty); ty += 16;
  }

  int[] q = getQuadrantCounts(avgX, avgY);
  if (q != null) {
    ty += 6;
    text("Quadrants vs averages", tx, ty); ty += 20;
    text("Q1 (+X,+Y): " + q[0], tx, ty); ty += 16;
    text("Q2 (-X,+Y): " + q[1], tx, ty); ty += 16;
    text("Q3 (-X,-Y): " + q[2], tx, ty); ty += 16;
    text("Q4 (+X,-Y): " + q[3], tx, ty); ty += 16;
  }
}

void drawStatusOverlay(int plotX, int plotY) {
  String[] lines = {
    "Visible points: " + getVisiblePointCount(),
    "Zoom: " + nf(zoomFactor, 0, 2) + "x",
    "Avg lines: " + (showAverageLines ? "on" : "off"),
    "Labels: " + (showPointLabels ? "on" : "off"),
    "Theme: " + (themeMode == THEME_DARK ? "dark" : "light"),
    "Palette: " + paletteName,
    "Custom colors: " + (customColorsActive ? "on" : "off")
  };

  textSize(11);
  float maxW = 0;
  for (int i = 0; i < lines.length; i++) maxW = max(maxW, textWidth(lines[i]));

  int bw = round(maxW) + 16;
  int bh = lines.length * 15 + 12;
  int bx = plotX + 8;
  int by = plotY + 8;

  noStroke();
  fill(statusOverlayFill);
  rect(bx, by, bw, bh);

  stroke(statusOverlayStroke);
  strokeWeight(1);
  noFill();
  rect(bx, by, bw, bh);

  noStroke();
  fill(textColor);
  textAlign(LEFT, TOP);

  int ty = by + 6;
  for (int i = 0; i < lines.length; i++) {
    text(lines[i], bx + 8, ty);
    ty += 15;
  }
}

void drawHelpOverlay(int x, int y, int plotW) {
  String[] lines = {
    "Controls",
    "Arrow keys pan",
    "+ / - zoom in/out",
    "S show all groups",
    "C clear selection",
    "X reset initial view",
    "A average lines",
    "I point labels",
    "G grid",
    "P details panel",
    "O status overlay",
    "H help overlay",
    "R restart animation",
    "M toggle light/dark",
    "B colorblind palette",
    "L pastel palette",
    "K high contrast palette",
    "U default palette",
    "Y toggle custom colors",
    "F FPS overlay"
  };

  textSize(11);
  float maxW = 0;
  for (int i = 0; i < lines.length; i++) maxW = max(maxW, textWidth(lines[i]));

  int bw = round(maxW) + 18;
  int bh = lines.length * 14 + 12;
  int bx = x + 8;
  int by = y;

  if (bx + bw > x + plotW) bx = x + plotW - bw - 8;

  noStroke();
  fill(helpOverlayFill);
  rect(bx, by, bw, bh);

  stroke(helpOverlayStroke);
  strokeWeight(1);
  noFill();
  rect(bx, by, bw, bh);

  noStroke();
  fill(textColor);
  textAlign(LEFT, TOP);

  int ty = by + 6;
  for (int i = 0; i < lines.length; i++) {
    text(lines[i], bx + 8, ty);
    ty += 14;
  }
}

void drawTooltip(String txt, int mx, int my) {
  textSize(12);
  float tw = textWidth(txt);
  int padding = 8;

  int bx = mx + 12;
  int by = my - 18;
  int bw = round(tw) + padding * 2;
  int bh = 22;

  if (bx + bw > width) bx = width - bw - 5;
  if (by < 5) by = 5;

  noStroke();
  fill(tooltipFill);
  rect(bx, by, bw, bh);

  stroke(tooltipStroke);
  strokeWeight(1);
  noFill();
  rect(bx, by, bw, bh);

  noStroke();
  fill(textColor);
  textAlign(LEFT, CENTER);
  text(txt, bx + padding, by + bh / 2.0);
}

void drawMessage(String msg, int x, int y) {
  fill(textColor);
  textAlign(LEFT, TOP);
  textSize(12);
  text(msg, x + 20, y + 20);
}

void drawFPSOverlay() {
  if (!showFPS) return;

  fill(textColor);
  textAlign(LEFT, TOP);
  textSize(12);
  text("FPS:" + nf(frameRate, 0, 2), 8, 8);
}

// =====================================================
// ANALYTICS / GEOMETRY
// =====================================================

void computePointGeometry(float plotX, float plotY, float plotW, float plotH,
                          float minX, float maxX, float minY, float maxY) {
  pointScreenX = new float[labels.length];
  pointScreenY = new float[labels.length];
  pointScreenR = new float[labels.length];

  float minSize = getVisibleMin(sizeValues);
  float maxSize = getVisibleMax(sizeValues);

  if (Float.isNaN(minSize) || Float.isNaN(maxSize) || abs(maxSize - minSize) < 0.000001) {
    minSize = 1;
    maxSize = 1;
  }

  for (int i = 0; i < labels.length; i++) {
    pointScreenX[i] = valueToScreenX(xValues[i], minX, maxX, plotX, plotW);
    pointScreenY[i] = valueToScreenY(yValues[i], minY, maxY, plotY, plotH);

    if (useBubbleSizes) {
      float t = (sizeValues[i] - minSize) / (maxSize - minSize);
      if (Float.isNaN(t)) t = 0;
      t = constrain(t, 0, 1);
      pointScreenR[i] = lerp(pointSizeMin, pointSizeMax, t);
    } else {
      pointScreenR[i] = pointSizeMin;
    }
  }

  geometryValid = true;
}

boolean isPointVisible(int i) {
  int g = getGroupIndex(groups[i]);
  return g >= 0 && g < groupVisible.length && groupVisible[g];
}

int getGroupIndex(String group) {
  for (int i = 0; i < uniqueGroups.length; i++) {
    if (uniqueGroups[i].equals(group)) return i;
  }
  return 0;
}

int getVisiblePointCount() {
  int count = 0;
  for (int i = 0; i < labels.length; i++) {
    if (isPointVisible(i)) count++;
  }
  return count;
}

int getVisibleGroupCount() {
  int count = 0;
  for (int i = 0; i < groupVisible.length; i++) {
    if (groupVisible[i]) count++;
  }
  return count;
}

boolean anyGroupVisible() {
  for (int i = 0; i < groupVisible.length; i++) {
    if (groupVisible[i]) return true;
  }
  return false;
}

float getVisibleMin(float[] arr) {
  float minV = Float.NaN;
  for (int i = 0; i < arr.length; i++) {
    if (!isPointVisible(i)) continue;
    if (Float.isNaN(minV) || arr[i] < minV) minV = arr[i];
  }
  return minV;
}

float getVisibleMax(float[] arr) {
  float maxV = Float.NaN;
  for (int i = 0; i < arr.length; i++) {
    if (!isPointVisible(i)) continue;
    if (Float.isNaN(maxV) || arr[i] > maxV) maxV = arr[i];
  }
  return maxV;
}

float getVisibleAverage(float[] arr) {
  float sum = 0;
  int count = 0;
  for (int i = 0; i < arr.length; i++) {
    if (!isPointVisible(i)) continue;
    sum += arr[i];
    count++;
  }
  return count > 0 ? sum / count : Float.NaN;
}

int[] getQuadrantCounts(float avgX, float avgY) {
  if (Float.isNaN(avgX) || Float.isNaN(avgY)) return null;

  int[] q = new int[4];
  for (int i = 0; i < labels.length; i++) {
    if (!isPointVisible(i)) continue;

    boolean right = xValues[i] >= avgX;
    boolean top = yValues[i] >= avgY;

    if (right && top) q[0]++;
    else if (!right && top) q[1]++;
    else if (!right) q[2]++;
    else q[3]++;
  }
  return q;
}

String buildTooltipText(int i) {
  String txt = labels[i] + " | " + xLabel + ": " + formatTick(xValues[i]) + ", " + yLabel + ": " + formatTick(yValues[i]);
  if (sizeLabel != null && sizeLabel.length() > 0) {
    txt += ", " + sizeLabel + ": " + formatTick(sizeValues[i]);
  }
  txt += ", Group: " + groups[i];
  return txt;
}

// =====================================================
// SCALE / FORMATTING
// =====================================================

float[] applyZoomAndPan(float minVal, float maxVal, float pan, float zoom) {
  float center = (minVal + maxVal) * 0.5;
  float range = (maxVal - minVal);
  if (abs(range) < 0.000001) range = 1;
  range /= zoom;
  center += pan * range;
  return new float[] { center - range * 0.5, center + range * 0.5 };
}

NiceScale computeScale(float minVal, float maxVal, int desiredTicks) {
  NiceScale scale = new NiceScale();

  if (!useNiceAxis) {
    scale.niceMin = minVal;
    scale.niceMax = maxVal;
    scale.tickCount = desiredTicks + 1;
    scale.tickSpacing = (maxVal - minVal) / desiredTicks;
    return scale;
  }

  if (abs(maxVal - minVal) < 0.000001) {
    maxVal += 1;
    minVal -= 1;
  }

  float range = niceNum(maxVal - minVal, false);
  float spacing = niceNum(range / desiredTicks, true);
  float niceMin = floor(minVal / spacing) * spacing;
  float niceMax = ceil(maxVal / spacing) * spacing;

  scale.niceMin = niceMin;
  scale.niceMax = niceMax;
  scale.tickSpacing = spacing;
  scale.tickCount = int(round((niceMax - niceMin) / spacing)) + 1;
  return scale;
}

float niceNum(float range, boolean roundValue) {
  float exponent = floor(log(range) / log(10));
  float fraction = range / pow(10, exponent);
  float niceFraction;

  if (roundValue) {
    if (fraction < 1.5) niceFraction = 1;
    else if (fraction < 3) niceFraction = 2;
    else if (fraction < 7) niceFraction = 5;
    else niceFraction = 10;
  } else {
    if (fraction <= 1) niceFraction = 1;
    else if (fraction <= 2) niceFraction = 2;
    else if (fraction <= 5) niceFraction = 5;
    else niceFraction = 10;
  }

  return niceFraction * pow(10, exponent);
}

float valueToScreenX(float value, float minVal, float maxVal, float plotX, float plotW) {
  return map(value, minVal, maxVal, plotX, plotX + plotW);
}

float valueToScreenY(float value, float minVal, float maxVal, float plotY, float plotH) {
  return map(value, minVal, maxVal, plotY + plotH, plotY);
}

String formatTick(float value) {
  float absV = abs(value);

  if (absV >= 1000000) return nf(value / 1000000.0, 0, 1) + "M";
  if (absV >= 1000) return nf(value / 1000.0, 0, 1) + "k";
  if (abs(value - round(value)) < 0.001) return str(int(round(value)));
  return nf(value, 0, 1);
}

// =====================================================
// COLOR / THEME
// =====================================================

void applyTheme() {
  if (themeMode == THEME_LIGHT) {
    backgroundColor = color(245);
    axisColor = color(30);
    gridColor = color(205);
    textColor = color(25);
    tooltipFill = color(255, 252);
    tooltipStroke = color(20);
    averageLineColor = color(55, 110, 230);
    detailsPanelFill = color(248, 248, 248);
    detailsPanelStroke = color(180);
    statusOverlayFill = color(248, 248, 248, 242);
    statusOverlayStroke = color(180);
    helpOverlayFill = color(248, 248, 248, 246);
    helpOverlayStroke = color(180);
    selectionStroke = color(0);
  } else {
    backgroundColor = color(18);
    axisColor = color(235);
    gridColor = color(58);
    textColor = color(242);
    tooltipFill = color(32, 32, 32, 250);
    tooltipStroke = color(235);
    averageLineColor = color(102, 179, 255);
    detailsPanelFill = color(28);
    detailsPanelStroke = color(90);
    statusOverlayFill = color(34, 34, 34, 242);
    statusOverlayStroke = color(100);
    helpOverlayFill = color(34, 34, 34, 246);
    helpOverlayStroke = color(100);
    selectionStroke = color(255);
  }

  palette = getPaletteByName(paletteName);
}

int[] getPaletteByName(String name) {
  if (name.equals("colorblind")) {
    return new int[] {
      color(0x00, 0x72, 0xB2),
      color(0xE6, 0x9F, 0x00),
      color(0x00, 0x9E, 0x73),
      color(0xD5, 0x5E, 0x00),
      color(0xCC, 0x79, 0xA7),
      color(0x56, 0xB4, 0xE9),
      color(0xF0, 0xE4, 0x42),
      color(0x00, 0x00, 0x00)
    };
  }

  if (name.equals("pastel")) {
    return new int[] {
      color(0x8D, 0xD3, 0xC7),
      color(0xFF, 0xFF, 0xB3),
      color(0xBE, 0xBA, 0xDA),
      color(0xFB, 0x80, 0x72),
      color(0x80, 0xB1, 0xD3),
      color(0xFD, 0xB4, 0x62),
      color(0xB3, 0xDE, 0x69),
      color(0xFC, 0xCD, 0xE5)
    };
  }

  if (name.equals("highcontrast")) {
    return new int[] {
      color(0x1F, 0x77, 0xB4),
      color(0xD6, 0x27, 0x28),
      color(0x2C, 0xA0, 0x2C),
      color(0x94, 0x67, 0xBD),
      color(0xFF, 0x7F, 0x0E),
      color(0x17, 0xBE, 0xCF),
      color(0x8C, 0x56, 0x4B),
      color(0xE3, 0x77, 0xC2)
    };
  }

  if (themeMode == THEME_DARK) {
    return new int[] {
      color(76, 201, 240),
      color(247, 37, 133),
      color(144, 190, 109),
      color(252, 163, 17),
      color(157, 78, 221),
      color(255, 107, 107),
      color(67, 170, 139),
      color(72, 149, 239)
    };
  }

  return new int[] {
    color(31, 119, 180),
    color(230, 159, 0),
    color(0, 158, 115),
    color(213, 94, 0),
    color(204, 121, 167),
    color(86, 180, 233),
    color(240, 228, 66),
    color(0)
  };
}

int resolveGroupColor(String groupName, int groupIndex) {
  if (customColorsActive && customGroupColorMap.containsKey(groupName)) {
    return customGroupColorMap.get(groupName);
  }
  return palette[groupIndex % palette.length];
}

void toggleCustomColors() {
  if (customColorsActive) {
    customColorsActive = false;
    return;
  }

  customGroupColorMap.clear();
  for (int i = 0; i < uniqueGroups.length; i++) {
    // simple alternate custom set
    customGroupColorMap.put(uniqueGroups[i], colorFromHSV((i * 57) % 360, 0.55, 0.95));
  }
  customColorsActive = true;
}

int colorFromHSV(float h, float s, float v) {
  float c = v * s;
  float x = c * (1 - abs((h / 60.0) % 2 - 1));
  float m = v - c;

  float r = 0, g = 0, b = 0;

  if (h < 60) {
    r = c; g = x; b = 0;
  } else if (h < 120) {
    r = x; g = c; b = 0;
  } else if (h < 180) {
    r = 0; g = c; b = x;
  } else if (h < 240) {
    r = 0; g = x; b = c;
  } else if (h < 300) {
    r = x; g = 0; b = c;
  } else {
    r = c; g = 0; b = x;
  }

  int ri = int((r + m) * 255);
  int gi = int((g + m) * 255);
  int bi = int((b + m) * 255);

  return color(ri, gi, bi);
}

int lighten(int c, int amt) {
  return color(
    min(255, int(red(c)) + amt),
    min(255, int(green(c)) + amt),
    min(255, int(blue(c)) + amt)
  );
}

// =====================================================
// STATE HELPERS
// =====================================================

void invalidateGeometry() {
  geometryValid = false;
  legendGeometryValid = false;
  hoverIndex = -1;
}

void clearSelection() {
  selectedIndex = -1;
}

void showAllGroups() {
  Arrays.fill(groupVisible, true);
  invalidateGeometry();
  restartAnimation();
}

void resetToInitialView() {
  clearSelection();
  hoverIndex = -1;
  zoomFactor = initialZoomFactor;
  panX = initialPanX;
  panY = initialPanY;
  showAverageLines = initialShowAverageLines;
  showPointLabels = initialShowPointLabels;
  showHelpOverlay = initialShowHelpOverlay;
  showStatusOverlay = initialShowStatusOverlay;
  showDetailsPanel = initialShowDetailsPanel;
  showAllGroups();
  restartAnimation();
}

void captureInitialState() {
  initialZoomFactor = zoomFactor;
  initialPanX = panX;
  initialPanY = panY;
  initialShowAverageLines = showAverageLines;
  initialShowPointLabels = showPointLabels;
  initialShowHelpOverlay = showHelpOverlay;
  initialShowStatusOverlay = showStatusOverlay;
  initialShowDetailsPanel = showDetailsPanel;
}

void restartAnimation() {
  animationStartMs = millis();
}

// =====================================================
// UTILS
// =====================================================

String safeString(String s) {
  return s == null ? "" : trim(s);
}

Float parseFloatSafe(String s) {
  try {
    return Float.parseFloat(trim(s));
  } catch (Exception e) {
    return null;
  }
}

float easeOutCubic(float t) {
  return 1 - pow(1 - t, 3);
}
