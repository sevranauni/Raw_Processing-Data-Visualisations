import java.util.Arrays;
import java.util.LinkedHashMap;

// =====================================================
// PURE PROCESSING ANALYTICAL LINE CHART
// =====================================================

// ---------------------------
// CSV SETTINGS
// ---------------------------
String CSV_FILE = "data3.csv";     // change if needed
String CATEGORY_COLUMN = "Category";

// ---------------------------
// DATA
// ---------------------------
Table table;

String[] rowNames;          // category labels from first column
String[] columnNames;       // series names from remaining columns
float[][] sourceValues;     // [series][row]

// current plotted data after transpose + paging
String[] plotXLabels;
String[] plotSeriesNames;
float[][] plotValues;       // [series][x]

LinkedHashMap<String, Boolean> visibilityBySeriesName = new LinkedHashMap<String, Boolean>();
boolean[] seriesVisible;

// ---------------------------
// INTERACTION / STATE
// ---------------------------
int hoveredSeries = -1;
int hoveredIndex = -1;
int selectedSeries = -1;
int selectedIndex = -1;

boolean gridVisible = true;
boolean helpVisible = true;
boolean statusVisible = true;
boolean detailsVisible = true;
boolean pointLabelsVisible = false;
boolean averageLineVisible = false;
boolean legendInteractive = true;
boolean animationEnabled = true;
boolean preserveCustomPaletteAcrossModeChange = true;
boolean darkMode = false;
boolean customColorsActive = false;
boolean showFPS = true;

int INTERP_CATEGORIES_ON_X = 0;
int INTERP_SERIES_ON_X = 1;
int axisInterpretation = INTERP_CATEGORIES_ON_X;

int pageSize = 6;
int currentPage = 0;

float referenceLineValue = 18;
String referenceLineLabel = "Target";

long animationStartMs = 0;
int animationDurationMs = 900;

// ---------------------------
// THEME / STYLING
// ---------------------------
int[] palette;
int[] currentSeriesColors;
int[] currentHoverColors;
int[] currentSelectedColors;
int[] savedPaletteBeforeCustom;

int backgroundColor;
int axisColor;
int gridColor;
int textColor;
int titleColor;
int tooltipFill;
int tooltipStroke;
int overlayFill;
int overlayStroke;
int legendFill;
int legendStroke;
int averageLineColor;
int referenceLineColor;
int selectedMarkerColor;

float leftPad = 90;
float rightPad = 170;
float topPad = 70;
float bottomPad = 95;
float pointRadius = 5;
float hitRadius = 10;

// ---------------------------
// GEOMETRY CACHE
// ---------------------------
int[] pointScreenX;
int[] pointScreenY;
int[] pointScreenSeries;
int[] pointScreenCategory;
int pointCount = 0;
boolean geometryValid = false;

// ---------------------------
// MISC
// ---------------------------
String title = "Sales Trend Line Chart";
String xLabel = "Year / Category";
String yLabel = "Units";

PFont uiFont;

class NiceAxis {
  float min;
  float max;
  float step;
  int tickCount;
}

// =====================================================
// SETUP / DRAW
// =====================================================

void settings() {
  size(1380, 820, P2D);
  smooth(4);
}

void setup() {
  surface.setTitle("Pure Processing Line Chart");
  uiFont = createFont("Arial", 12);
  textFont(uiFont);

  applyLightThemeColors();
  palette = defaultLightPalette();

  table = loadTable(CSV_FILE, "header");
  if (table == null) {
    println("Could not load " + CSV_FILE);
    exit();
  }

  loadDataFromTable(table, CATEGORY_COLUMN);
  rebuildPlotData();
  restartAnimation();
}

void draw() {
  geometryValid = false;
  clearPointBuffers();

  background(backgroundColor);

  if (plotXLabels == null || plotValues == null) {
    drawMessage("No line data set", 0, 0, width, height);
    drawFPSOverlay();
    return;
  }

  float plotX = leftPad;
  float plotY = topPad;
  float plotW = width - leftPad - rightPad;
  float plotH = height - topPad - bottomPad;

  if (plotW <= 10 || plotH <= 10) {
    drawFPSOverlay();
    return;
  }

  updateHover(mouseX, mouseY);

  float yMin = Float.POSITIVE_INFINITY;
  float yMax = Float.NEGATIVE_INFINITY;

  for (int s = 0; s < plotValues.length; s++) {
    if (!seriesVisible[s]) continue;
    for (int i = 0; i < plotValues[s].length; i++) {
      float v = plotValues[s][i];
      if (Float.isNaN(v)) continue;
      yMin = min(yMin, v);
      yMax = max(yMax, v);
    }
  }

  if (!Float.isNaN(referenceLineValue)) {
    yMin = min(yMin, referenceLineValue);
    yMax = max(yMax, referenceLineValue);
  }

  if (yMin == Float.POSITIVE_INFINITY || yMax == Float.NEGATIVE_INFINITY) {
    yMin = 0;
    yMax = 1;
  }

  NiceAxis axis = computeNiceAxis(yMin, yMax, 6);
  yMin = axis.min;
  yMax = axis.max;

  if (gridVisible) drawGrid(plotX, plotY, plotW, plotH, axis);
  drawAxes(plotX, plotY, plotW, plotH, axis);

  if (!Float.isNaN(referenceLineValue)) {
    drawReferenceLine(plotX, plotY, plotW, plotH, yMin, yMax);
  }

  if (averageLineVisible) {
    drawAverageLine(plotX, plotY, plotW, plotH, yMin, yMax);
  }

  float anim = animationEnabled
    ? constrain((millis() - animationStartMs) / float(animationDurationMs), 0, 1)
    : 1;
  float eased = 1 - pow(1 - anim, 3);

  int requiredPointCount = countDrawablePoints();
  pointScreenX = new int[requiredPointCount];
  pointScreenY = new int[requiredPointCount];
  pointScreenSeries = new int[requiredPointCount];
  pointScreenCategory = new int[requiredPointCount];
  pointCount = 0;

  int visibleCount = max(1, plotXLabels.length - 1);

  for (int s = 0; s < plotValues.length; s++) {
    if (!seriesVisible[s]) continue;

    noFill();
    stroke(currentSeriesColors[s]);
    strokeWeight((selectedSeries == s) ? 3.0 : 2.2);
    beginShape();
    for (int i = 0; i < plotXLabels.length; i++) {
      float v = plotValues[s][i];
      if (Float.isNaN(v)) continue;

      float px = (plotXLabels.length == 1)
        ? plotX + plotW * 0.5
        : plotX + (i / float(visibleCount)) * plotW;

      float finalPy = mapValueToY(v, plotY, plotH, yMin, yMax);
      float py = plotY + plotH - (plotY + plotH - finalPy) * eased;
      vertex(px, py);
    }
    endShape();

    for (int i = 0; i < plotXLabels.length; i++) {
      float v = plotValues[s][i];
      if (Float.isNaN(v)) continue;

      float px = (plotXLabels.length == 1)
        ? plotX + plotW * 0.5
        : plotX + (i / float(visibleCount)) * plotW;

      float finalPy = mapValueToY(v, plotY, plotH, yMin, yMax);
      float py = plotY + plotH - (plotY + plotH - finalPy) * eased;

      if (pointCount < requiredPointCount) {
        pointScreenX[pointCount] = round(px);
        pointScreenY[pointCount] = round(py);
        pointScreenSeries[pointCount] = s;
        pointScreenCategory[pointCount] = i;
        pointCount++;
      }

      int fillColor = currentSeriesColors[s];
      if (hoveredSeries == s && hoveredIndex == i) fillColor = currentHoverColors[s];
      if (selectedSeries == s && selectedIndex == i) fillColor = currentSelectedColors[s];

      noStroke();
      fill(fillColor);
      float r = pointRadius
        + ((hoveredSeries == s && hoveredIndex == i) ? 2.5 : 0)
        + ((selectedSeries == s && selectedIndex == i) ? 1.5 : 0);
      ellipse(px, py, r * 2, r * 2);

      if (selectedSeries == s && selectedIndex == i) {
        noFill();
        stroke(selectedMarkerColor);
        strokeWeight(1.5);
        ellipse(px, py, r * 2 + 6, r * 2 + 6);
      }

      if (pointLabelsVisible) {
        fill(textColor);
        textAlign(CENTER, BOTTOM);
        text(formatNumber(v), px, py - 8);
      }
    }
  }

  geometryValid = true;

  drawLegend(int(width - rightPad + 18), 86);
  drawTitleAndLabels(0, 0, width, height);

  if (hoveredSeries >= 0 && hoveredIndex >= 0) {
    drawTooltip(hoveredSeries, hoveredIndex);
  } else if (selectedSeries >= 0 && selectedIndex >= 0) {
    drawTooltip(selectedSeries, selectedIndex);
  }

  if (statusVisible) drawStatusOverlay(8, 8);
  if (detailsVisible) drawDetailsPanel(width - 220, height - 140);
  if (helpVisible) drawHelpOverlay(8, height - 150);

  drawFPSOverlay();
}

// =====================================================
// DATA LOADING
// =====================================================

void loadDataFromTable(Table t, String categoryCol) {
  if (t == null) return;

  int categoryIndex = t.getColumnIndex(categoryCol);
  if (categoryIndex < 0) {
    categoryIndex = 0;
  }

  int totalCols = t.getColumnCount();
  int seriesCount = totalCols - 1;
  int rowCount = t.getRowCount();

  rowNames = new String[rowCount];
  columnNames = new String[seriesCount];
  sourceValues = new float[seriesCount][rowCount];

  int s = 0;
  for (int c = 0; c < totalCols; c++) {
    if (c == categoryIndex) continue;
    columnNames[s] = t.getColumnTitle(c);
    s++;
  }

  int r = 0;
  for (TableRow row : t.rows()) {
    rowNames[r] = row.getString(categoryIndex);

    s = 0;
    for (int c = 0; c < totalCols; c++) {
      if (c == categoryIndex) continue;
      try {
        sourceValues[s][r] = row.getFloat(c);
      } catch (Exception e) {
        sourceValues[s][r] = Float.NaN;
      }
      s++;
    }
    r++;
  }

  visibilityBySeriesName.clear();
}

// =====================================================
// REBUILD / VIEW LOGIC
// =====================================================

void rebuildPlotData() {
  if (rowNames == null || columnNames == null || sourceValues == null) return;

  selectedSeries = -1;
  selectedIndex = -1;
  hoveredSeries = -1;
  hoveredIndex = -1;
  clearPointBuffers();

  if (axisInterpretation == INTERP_CATEGORIES_ON_X) {
    int total = rowNames.length;
    int start = 0;
    int end = total;

    if (pageSize < Integer.MAX_VALUE) {
      start = currentPage * pageSize;
      end = min(total, start + pageSize);
      if (start >= total) {
        currentPage = 0;
        start = 0;
        end = min(total, pageSize);
      }
    }

    plotXLabels = Arrays.copyOfRange(rowNames, start, end);
    plotSeriesNames = Arrays.copyOf(columnNames, columnNames.length);
    plotValues = new float[plotSeriesNames.length][plotXLabels.length];

    for (int s = 0; s < plotSeriesNames.length; s++) {
      for (int i = start; i < end; i++) {
        plotValues[s][i - start] = sourceValues[s][i];
      }
    }
  } else {
    int total = rowNames.length;
    int start = 0;
    int end = total;

    if (pageSize < Integer.MAX_VALUE) {
      start = currentPage * pageSize;
      end = min(total, start + pageSize);
      if (start >= total) {
        currentPage = 0;
        start = 0;
        end = min(total, pageSize);
      }
    }

    plotXLabels = Arrays.copyOf(columnNames, columnNames.length);
    plotSeriesNames = Arrays.copyOfRange(rowNames, start, end);
    plotValues = new float[plotSeriesNames.length][plotXLabels.length];

    for (int r = start; r < end; r++) {
      for (int c = 0; c < columnNames.length; c++) {
        plotValues[r - start][c] = sourceValues[c][r];
      }
    }
  }

  seriesVisible = new boolean[plotSeriesNames.length];
  for (int i = 0; i < plotSeriesNames.length; i++) {
    String name = plotSeriesNames[i];
    if (visibilityBySeriesName.containsKey(name)) {
      seriesVisible[i] = visibilityBySeriesName.get(name);
    } else {
      seriesVisible[i] = true;
      visibilityBySeriesName.put(name, true);
    }
  }

  ensurePaletteCapacity();
}

// =====================================================
// INPUT
// =====================================================

void mousePressed() {
  if (hitLegend(mouseX, mouseY)) return;

  int foundSeries = -1;
  int foundIndex = -1;
  float bestDist = Float.MAX_VALUE;

  if (pointScreenX != null && pointScreenY != null &&
      pointScreenSeries != null && pointScreenCategory != null) {

    int n = min(
      min(pointCount, min(pointScreenX.length, pointScreenY.length)),
      min(pointScreenSeries.length, pointScreenCategory.length)
    );

    for (int i = 0; i < n; i++) {
      float dx = mouseX - pointScreenX[i];
      float dy = mouseY - pointScreenY[i];
      float d2 = dx * dx + dy * dy;

      if (d2 < bestDist && d2 <= hitRadius * hitRadius) {
        bestDist = d2;
        foundSeries = pointScreenSeries[i];
        foundIndex = pointScreenCategory[i];
      }
    }
  }

  if (foundSeries >= 0 && foundIndex >= 0) {
    selectedSeries = foundSeries;
    selectedIndex = foundIndex;
  } else {
    selectedSeries = -1;
    selectedIndex = -1;
  }
}

void keyPressed() {
  if (keyCode == ESC) {
    key = 0;
  }

  if (key == 'h' || key == 'H') helpVisible = !helpVisible;
  else if (key == 'o' || key == 'O') statusVisible = !statusVisible;
  else if (key == 'p' || key == 'P') detailsVisible = !detailsVisible;
  else if (key == 'g' || key == 'G') gridVisible = !gridVisible;
  else if (key == 'i' || key == 'I') pointLabelsVisible = !pointLabelsVisible;
  else if (key == 'a' || key == 'A') averageLineVisible = !averageLineVisible;
  else if (key == 'm' || key == 'M') toggleMode();
  else if (key == 'b' || key == 'B') setPaletteByName("colorblind");
  else if (key == 'l' || key == 'L') setPaletteByName("pastel");
  else if (key == 'k' || key == 'K') setPaletteByName("highcontrast");
  else if (key == 'u' || key == 'U') setPaletteByName("default");
  else if (key == 'y' || key == 'Y') toggleCustomColors();
  else if (key == 'q' || key == 'Q') {
    toggleAxisInterpretation();
    return;
  }
  else if (key == 'r' || key == 'R') restartAnimation();
  else if (key == 'x' || key == 'X') resetView();
  else if (key == 'f' || key == 'F') showFPS = !showFPS;
  else if (keyCode == LEFT) {
    if (currentPage > 0) {
      currentPage--;
      rebuildPlotData();
      restartAnimation();
    }
  }
  else if (keyCode == RIGHT) {
    if (canGoToNextPage()) {
      currentPage++;
      rebuildPlotData();
      restartAnimation();
    }
  }
}

// =====================================================
// HOVER
// =====================================================

void updateHover(int mouseX, int mouseY) {
  hoveredSeries = -1;
  hoveredIndex = -1;

  if (!geometryValid) return;
  if (pointScreenX == null || pointScreenY == null) return;
  if (pointScreenSeries == null || pointScreenCategory == null) return;

  int n = min(
    min(pointCount, min(pointScreenX.length, pointScreenY.length)),
    min(pointScreenSeries.length, pointScreenCategory.length)
  );

  for (int i = 0; i < n; i++) {
    int sx = pointScreenX[i];
    int sy = pointScreenY[i];

    float dx = mouseX - sx;
    float dy = mouseY - sy;
    float rr = pointRadius + 4;

    if (dx * dx + dy * dy <= rr * rr) {
      int s = pointScreenSeries[i];
      int c = pointScreenCategory[i];

      if (s >= 0 && c >= 0) {
        hoveredSeries = s;
        hoveredIndex = c;
        return;
      }
    }
  }
}

// =====================================================
// DRAW HELPERS
// =====================================================

void drawGrid(float plotX, float plotY, float plotW, float plotH, NiceAxis axis) {
  stroke(gridColor);
  strokeWeight(1);

  for (int i = 0; i < axis.tickCount; i++) {
    float v = axis.min + i * axis.step;
    float gy = mapValueToY(v, plotY, plotH, axis.min, axis.max);
    line(plotX, gy, plotX + plotW, gy);
  }

  int count = plotXLabels.length;
  for (int i = 0; i < count; i++) {
    float gx = (count == 1)
      ? plotX + plotW * 0.5
      : plotX + (i / float(max(1, count - 1))) * plotW;
    line(gx, plotY, gx, plotY + plotH);
  }
}

void drawAxes(float plotX, float plotY, float plotW, float plotH, NiceAxis axis) {
  stroke(axisColor);
  strokeWeight(1.3);
  line(plotX, plotY, plotX, plotY + plotH);
  line(plotX, plotY + plotH, plotX + plotW, plotY + plotH);

  fill(textColor);
  textAlign(RIGHT, CENTER);
  textSize(12);
  for (int i = 0; i < axis.tickCount; i++) {
    float v = axis.min + i * axis.step;
    float gy = mapValueToY(v, plotY, plotH, axis.min, axis.max);
    text(formatAxisNumber(v), plotX - 8, gy);
  }

  textAlign(CENTER, TOP);
  int count = plotXLabels.length;
  for (int i = 0; i < count; i++) {
    float gx = (count == 1)
      ? plotX + plotW * 0.5
      : plotX + (i / float(max(1, count - 1))) * plotW;
    pushMatrix();
    translate(gx, plotY + plotH + 10);
    rotate(-0.45);
    fill(textColor);
    text(plotXLabels[i], 0, 0);
    popMatrix();
  }
}

void drawTitleAndLabels(int x, int y, int w, int h) {
  fill(titleColor);
  textAlign(CENTER, TOP);
  textSize(18);
  text(title, x + w * 0.5, y + 12);

  fill(textColor);
  textSize(12);
  textAlign(CENTER, BOTTOM);
  text(xLabel, x + (w - rightPad + leftPad) * 0.5, y + h - 8);

  pushMatrix();
  translate(x + 18, y + h * 0.5);
  rotate(-HALF_PI);
  textAlign(CENTER, TOP);
  text(yLabel, 0, 0);
  popMatrix();
}

void drawLegend(int x, int y) {
  if (plotSeriesNames == null) return;
  int rowH = 22;
  int boxW = 145;
  int boxH = plotSeriesNames.length * rowH + 12;

  noStroke();
  fill(legendFill);
  rect(x, y, boxW, boxH, 8);

  stroke(legendStroke);
  noFill();
  rect(x, y, boxW, boxH, 8);

  for (int i = 0; i < plotSeriesNames.length; i++) {
    int yy = y + 8 + i * rowH;
    noStroke();
    fill(seriesVisible[i] ? currentSeriesColors[i] : color(153));
    rect(x + 8, yy + 4, 12, 12, 3);
    fill(textColor);
    textAlign(LEFT, TOP);
    text(plotSeriesNames[i], x + 28, yy + 2);
  }
}

boolean hitLegend(int mouseX, int mouseY) {
  if (!legendInteractive || plotSeriesNames == null) return false;

  int x = int(width - rightPad + 18);
  int y = 86;
  int rowH = 22;
  int boxW = 145;
  int boxH = plotSeriesNames.length * rowH + 12;

  if (mouseX < x || mouseX > x + boxW || mouseY < y || mouseY > y + boxH) return false;

  int row = (mouseY - (y + 8)) / rowH;
  if (row >= 0 && row < plotSeriesNames.length) {
    seriesVisible[row] = !seriesVisible[row];
    visibilityBySeriesName.put(plotSeriesNames[row], seriesVisible[row]);
    restartAnimation();
    return true;
  }

  return false;
}

void drawTooltip(int s, int i) {
  String sName = plotSeriesNames[s];
  String cat = plotXLabels[i];
  float v = plotValues[s][i];

  String line1 = cat;
  String line2 = sName + ": " + formatNumber(v);

  float tw = max(textWidth(line1), textWidth(line2)) + 18;
  float th = 36;
  float tx = pointScreenPositionX(s, i) + 12;
  float ty = pointScreenPositionY(s, i) - 42;

  noStroke();
  fill(tooltipFill);
  rect(tx, ty, tw, th, 6);

  stroke(tooltipStroke);
  noFill();
  rect(tx, ty, tw, th, 6);

  fill(textColor);
  textAlign(LEFT, TOP);
  text(line1, tx + 8, ty + 6);
  text(line2, tx + 8, ty + 20);
}

void drawStatusOverlay(int x, int y) {
  String mode = darkMode ? "Light".equals("") ? "" : "Dark" : "Light";
  String pageText = (pageSize >= Integer.MAX_VALUE) ? "All" : (currentPage + 1) + "/" + totalPages();
  String interp = isTransposed() ? "Series-on-X" : "Categories-on-X";

  String txt =
    "Mode: " + mode +
    "\nInterpretation: " + interp +
    "\nPalette keys: B/L/K/U" +
    "\nPage: " + pageText +
    "\nCustom colors: " + (customColorsActive ? "On" : "Off");

  drawOverlayBox(txt, x, y);
}

void drawDetailsPanel(int x, int y) {
  String txt;
  if (selectedSeries >= 0 && selectedIndex >= 0) {
    txt = "Selected Point\nSeries: " + plotSeriesNames[selectedSeries] +
      "\nX: " + plotXLabels[selectedIndex] +
      "\nValue: " + formatNumber(plotValues[selectedSeries][selectedIndex]);
  } else {
    txt = "Selected Point\nNone";
  }
  drawOverlayBox(txt, x, y);
}

void drawHelpOverlay(int x, int y) {
  String txt =
    "Controls\n" +
    "Click point: select\n" +
    "Click legend: toggle series\n" +
    "Left/Right: pages\n" +
    "Q: transpose x/series\n" +
    "M: theme   B/L/K/U: palettes\n" +
    "Y: custom colors\n" +
    "A: average line  G: grid\n" +
    "I: point labels  R: animate\n" +
    "H/O/P: overlays  X: reset\n" +
    "F: FPS";

  drawOverlayBox(txt, x, y);
}

void drawOverlayBox(String txt, int x, int y) {
  String[] lines = split(txt, '\n');
  float maxW = 0;
  for (int i = 0; i < lines.length; i++) {
    maxW = max(maxW, textWidth(lines[i]));
  }

  float bw = maxW + 18;
  float bh = lines.length * 14 + 12;

  noStroke();
  fill(overlayFill);
  rect(x, y, bw, bh, 8);

  stroke(overlayStroke);
  noFill();
  rect(x, y, bw, bh, 8);

  fill(textColor);
  textAlign(LEFT, TOP);
  float ty = y + 6;
  for (int i = 0; i < lines.length; i++) {
    text(lines[i], x + 8, ty);
    ty += 14;
  }
}

void drawAverageLine(float plotX, float plotY, float plotW, float plotH, float yMin, float yMax) {
  float sum = 0;
  int count = 0;
  for (int s = 0; s < plotValues.length; s++) {
    if (!seriesVisible[s]) continue;
    for (int i = 0; i < plotValues[s].length; i++) {
      float v = plotValues[s][i];
      if (!Float.isNaN(v)) {
        sum += v;
        count++;
      }
    }
  }

  if (count == 0) return;

  float avg = sum / count;
  float py = mapValueToY(avg, plotY, plotH, yMin, yMax);

  stroke(averageLineColor);
  strokeWeight(1.5);
  line(plotX, py, plotX + plotW, py);

  fill(averageLineColor);
  textAlign(LEFT, BOTTOM);
  text("Avg " + formatNumber(avg), plotX + 4, py - 2);
}

void drawReferenceLine(float plotX, float plotY, float plotW, float plotH, float yMin, float yMax) {
  float py = mapValueToY(referenceLineValue, plotY, plotH, yMin, yMax);

  stroke(referenceLineColor);
  strokeWeight(1.5);
  line(plotX, py, plotX + plotW, py);

  fill(referenceLineColor);
  textAlign(LEFT, BOTTOM);

  String label = referenceLineLabel.length() == 0
    ? "Ref " + formatNumber(referenceLineValue)
    : referenceLineLabel + " " + formatNumber(referenceLineValue);

  text(label, plotX + 4, py - 2);
}

void drawMessage(String msg, int x, int y, int w, int h) {
  fill(245);
  rect(x, y, w, h);
  fill(40);
  textAlign(CENTER, CENTER);
  text(msg, x + w * 0.5, y + h * 0.5);
}

void drawFPSOverlay() {
  if (!showFPS) return;
  fill(textColor);
  textAlign(LEFT, TOP);
  textSize(12);
  text("FPS:" + nf(frameRate, 0, 2), 8, 8);
}

// =====================================================
// UTILITY / INTERNALS
// =====================================================

void resetView() {
  visibilityBySeriesName.clear();
  clearPointBuffers();
  selectedSeries = -1;
  selectedIndex = -1;
  currentPage = 0;
  rebuildPlotData();
  restartAnimation();
}

void clearPointBuffers() {
  pointScreenX = null;
  pointScreenY = null;
  pointScreenSeries = null;
  pointScreenCategory = null;
  pointCount = 0;
  geometryValid = false;
}

void restartAnimation() {
  animationStartMs = millis();
}

boolean canGoToNextPage() {
  return currentPage < totalPages() - 1;
}

int totalPages() {
  if (rowNames == null || pageSize >= Integer.MAX_VALUE) return 1;
  return max(1, int(ceil(rowNames.length / float(pageSize))));
}

boolean isTransposed() {
  return axisInterpretation == INTERP_SERIES_ON_X;
}

void toggleAxisInterpretation() {
  clearPointBuffers();
  selectedSeries = -1;
  selectedIndex = -1;
  axisInterpretation = isTransposed() ? INTERP_CATEGORIES_ON_X : INTERP_SERIES_ON_X;
  currentPage = 0;
  rebuildPlotData();
  clearPointBuffers();
  restartAnimation();
}

int countDrawablePoints() {
  if (plotValues == null || seriesVisible == null) return 0;
  int count = 0;
  for (int s = 0; s < plotValues.length; s++) {
    if (!seriesVisible[s]) continue;
    for (int i = 0; i < plotValues[s].length; i++) {
      if (!Float.isNaN(plotValues[s][i])) count++;
    }
  }
  return count;
}

float mapValueToY(float v, float plotY, float plotH, float yMin, float yMax) {
  return plotY + plotH - ((v - yMin) / (yMax - yMin)) * plotH;
}

String formatAxisNumber(float v) {
  if (abs(v - round(v)) < 0.001) return str(int(round(v)));
  return nf(v, 0, 1);
}

String formatNumber(float v) {
  if (abs(v - round(v)) < 0.001) return str(int(round(v)));
  return nf(v, 0, 1);
}

float pointScreenPositionX(int s, int i) {
  if (pointScreenX == null) return 0;
  for (int k = 0; k < pointCount; k++) {
    if (pointScreenSeries[k] == s && pointScreenCategory[k] == i) return pointScreenX[k];
  }
  return 0;
}

float pointScreenPositionY(int s, int i) {
  if (pointScreenY == null) return 0;
  for (int k = 0; k < pointCount; k++) {
    if (pointScreenSeries[k] == s && pointScreenCategory[k] == i) return pointScreenY[k];
  }
  return 0;
}

NiceAxis computeNiceAxis(float minV, float maxV, int targetTicks) {
  NiceAxis axis = new NiceAxis();

  if (Float.isNaN(minV) || Float.isNaN(maxV)) {
    minV = 0;
    maxV = 1;
  }

  if (abs(maxV - minV) < 0.0001) {
    maxV += 1;
    minV -= 1;
  }

  float range = niceNum(maxV - minV, false);
  float step = niceNum(range / (targetTicks - 1), true);
  float niceMin = floor(minV / step) * step;
  float niceMax = ceil(maxV / step) * step;

  axis.min = niceMin;
  axis.max = niceMax;
  axis.step = step;
  axis.tickCount = int(round((niceMax - niceMin) / step)) + 1;

  return axis;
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

// =====================================================
// PALETTE / COLOR
// =====================================================

void ensurePaletteCapacity() {
  if (plotSeriesNames == null) return;

  currentSeriesColors = new int[plotSeriesNames.length];
  currentHoverColors = new int[plotSeriesNames.length];
  currentSelectedColors = new int[plotSeriesNames.length];

  for (int i = 0; i < plotSeriesNames.length; i++) {
    int base = palette[i % palette.length];
    currentSeriesColors[i] = base;
    currentHoverColors[i] = lighten(base, 18);
    currentSelectedColors[i] = lighten(base, 35);
  }
}

void applyLightThemeColors() {
  darkMode = false;
  backgroundColor = color(245);
  axisColor = color(30);
  gridColor = color(205);
  textColor = color(25);
  titleColor = color(25);
  tooltipFill = color(255, 252);
  tooltipStroke = color(30);
  overlayFill = color(248, 248, 248, 240);
  overlayStroke = color(180);
  legendFill = color(248, 248, 248, 240);
  legendStroke = color(180);
  averageLineColor = color(60, 110, 220);
  referenceLineColor = color(220, 60, 60);
  selectedMarkerColor = color(0);
}

void applyDarkThemeColors() {
  darkMode = true;
  backgroundColor = color(18);
  axisColor = color(230);
  gridColor = color(60);
  textColor = color(240);
  titleColor = color(240);
  tooltipFill = color(34, 34, 34, 248);
  tooltipStroke = color(220);
  overlayFill = color(36, 36, 36, 238);
  overlayStroke = color(100);
  legendFill = color(36, 36, 36, 238);
  legendStroke = color(100);
  averageLineColor = color(102, 179, 255);
  referenceLineColor = color(255, 107, 107);
  selectedMarkerColor = color(255);
}

void toggleMode() {
  if (darkMode) {
    setLightMode();
  } else {
    setDarkMode();
  }
}

void setLightMode() {
  darkMode = false;
  applyLightThemeColors();
  if (!preserveCustomPaletteAcrossModeChange) {
    palette = defaultLightPalette();
    customColorsActive = false;
  }
  ensurePaletteCapacity();
  restartAnimation();
}

void setDarkMode() {
  darkMode = true;
  applyDarkThemeColors();
  if (!preserveCustomPaletteAcrossModeChange) {
    palette = defaultDarkPalette();
    customColorsActive = false;
  }
  ensurePaletteCapacity();
  restartAnimation();
}

void setPaletteByName(String paletteName) {
  if (paletteName == null) return;

  String key = paletteName.toLowerCase();

  if (key.equals("default")) {
    palette = darkMode ? defaultDarkPalette() : defaultLightPalette();
  } else if (key.equals("colorblind")) {
    palette = new int[] {
      color(0x00, 0x72, 0xB2),
      color(0xE6, 0x9F, 0x00),
      color(0x00, 0x9E, 0x73),
      color(0xD5, 0x5E, 0x00),
      color(0xCC, 0x79, 0xA7),
      color(0x56, 0xB4, 0xE9),
      color(0xF0, 0xE4, 0x42),
      color(0x00, 0x00, 0x00)
    };
  } else if (key.equals("pastel")) {
    palette = new int[] {
      color(0x8D, 0xD3, 0xC7),
      color(0xFF, 0xFF, 0xB3),
      color(0xBE, 0xBA, 0xDA),
      color(0xFB, 0x80, 0x72),
      color(0x80, 0xB1, 0xD3),
      color(0xFD, 0xB4, 0x62),
      color(0xB3, 0xDE, 0x69),
      color(0xFC, 0xCD, 0xE5)
    };
  } else if (key.equals("highcontrast")) {
    palette = new int[] {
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

  customColorsActive = false;
  ensurePaletteCapacity();
  restartAnimation();
}

void toggleCustomColors() {
  if (plotSeriesNames == null) return;

  if (customColorsActive) {
    customColorsActive = false;
    if (savedPaletteBeforeCustom != null) {
      palette = Arrays.copyOf(savedPaletteBeforeCustom, savedPaletteBeforeCustom.length);
    }
    ensurePaletteCapacity();
  } else {
    savedPaletteBeforeCustom = (palette == null) ? null : Arrays.copyOf(palette, palette.length);
    palette = new int[max(1, plotSeriesNames.length)];
    for (int i = 0; i < plotSeriesNames.length; i++) {
      palette[i] = vividPresetColor(i, plotSeriesNames.length);
    }
    customColorsActive = true;
    ensurePaletteCapacity();
  }

  restartAnimation();
}

int[] defaultLightPalette() {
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

int[] defaultDarkPalette() {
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

int vividPresetColor(int index, int total) {
  float hue = map(index, 0, max(1, total), 0, 255);
  colorMode(HSB, 255);
  int c = color(hue, 190, 240);
  colorMode(RGB, 255);
  return c;
}

int lighten(int c, int amt) {
  return color(
    min(255, int(red(c)) + amt),
    min(255, int(green(c)) + amt),
    min(255, int(blue(c)) + amt)
  );
}
