import java.util.Arrays;
import java.util.Comparator;

Table table;

String[] allCategories;
String[] seriesNames;
float[][] allValues;

String[] viewCategories;
float[][] viewValues;

boolean[] seriesVisible;
boolean showFPS = true;

int currentPage = 0;
int pageSize = 6;

int sortSeries = 0;
boolean sortDescending = true;

boolean useTopN = false;
int topN = 8;
boolean topNInputMode = false;
String topNBuffer = "";

int chartMode = 0; // 0 grouped, 1 stacked, 2 percent stacked

boolean darkMode = false;
boolean showHelp = true;
boolean showStatus = true;
boolean showDetails = true;
boolean showValueLabels = false;
boolean showAverageLine = true;
boolean showTargetLine = true;

float targetValue = 18;

int hoverRow = -1;
int hoverSeries = -1;
int selectedRow = -1;
int selectedSeries = -1;

int legendX, legendY, legendW, legendH;
int[] legendRowY;

int[][] barX, barY, barW, barH;
int[] visibleDataIndices;

int marginLeft = 90;
int marginRight = 40;
int marginTop = 80;
int marginBottom = 120;
int detailsPanelWidth = 230;

int bgColor, axisColor, gridColor, textColor, panelFill, panelStroke;
int tooltipFill, tooltipStroke, targetLineColor, avgLineColor;
int[] palette;

PFont uiFont;

void settings() {
  size(1365, 836, P2D);
  smooth(4);
}

void setup() {
  surface.setTitle("Pure Processing Analytical Bar Chart");
  uiFont = createFont("Arial", 12);
  textFont(uiFont);

  applyTheme();

  table = loadTable("data3.csv", "header");
  loadDataFromTable(table);

  rebuildView();
}

void draw() {
  applyTheme();
  updateHover();

  background(bgColor);

  int panelW = showDetails ? detailsPanelWidth : 0;
  int plotX = marginLeft;
  int plotY = marginTop;
  int plotW = width - marginLeft - marginRight - panelW;
  int plotH = height - marginTop - marginBottom;

  drawTitle(plotX, plotY, plotW);
  drawAxesAndChart(plotX, plotY, plotW, plotH);

  drawLegend(plotX + plotW - 10, plotY + 10);

  if (showStatus) drawStatusOverlay(plotX, plotY);
  if (showHelp) drawHelpOverlay(plotX, plotY + 78);
  if (showDetails) drawDetailsPanel(width - panelW + 12, plotY, panelW - 24, plotH);
  if (topNInputMode) drawTopNInputOverlay(plotX, plotY, plotW, plotH);

  if (hoverRow >= 0 && hoverSeries >= 0 && isSeriesVisible(hoverSeries)) {
    drawTooltip(getTooltipText(), mouseX + 14, mouseY + 14);
  }

  drawFPSOverlay();
}

void drawTitle(int plotX, int plotY, int plotW) {
  fill(textColor);
  textAlign(CENTER, CENTER);
  textSize(26);
  text("Sales by Year", plotX + plotW * 0.5, 58);
}

void loadDataFromTable(Table t) {
  if (t == null || t.getRowCount() == 0 || t.getColumnCount() < 2) {
    println("CSV missing or invalid.");
    exit();
  }

  int rows = t.getRowCount();
  int cols = t.getColumnCount();

  allCategories = new String[rows];
  seriesNames = new String[cols - 1];
  allValues = new float[rows][cols - 1];

  for (int c = 1; c < cols; c++) {
    seriesNames[c - 1] = t.getColumnTitle(c);
  }

  for (int r = 0; r < rows; r++) {
    TableRow row = t.getRow(r);
    allCategories[r] = row.getString(0);

    for (int c = 1; c < cols; c++) {
      allValues[r][c - 1] = parseFloatSafe(row.getString(c));
    }
  }

  seriesVisible = new boolean[seriesNames.length];
  Arrays.fill(seriesVisible, true);
}

float parseFloatSafe(String s) {
  try {
    return Float.parseFloat(trim(s));
  } 
  catch (Exception e) {
    return 0;
  }
}

void rebuildView() {
  int rowCount = allCategories.length;
  Integer[] order = new Integer[rowCount];
  for (int i = 0; i < rowCount; i++) order[i] = i;

  final int seriesIndex = constrain(sortSeries, 0, seriesNames.length - 1);
  final int dir = sortDescending ? -1 : 1;

  Arrays.sort(order, new Comparator<Integer>() {
    public int compare(Integer a, Integer b) {
      float va = allValues[a][seriesIndex];
      float vb = allValues[b][seriesIndex];
      if (va < vb) return -1 * dir;
      if (va > vb) return 1 * dir;
      return 0;
    }
  });

  int limit = useTopN ? min(topN, order.length) : order.length;

  viewCategories = new String[limit];
  viewValues = new float[limit][seriesNames.length];

  for (int i = 0; i < limit; i++) {
    int src = order[i];
    viewCategories[i] = allCategories[src];
    for (int j = 0; j < seriesNames.length; j++) {
      viewValues[i][j] = allValues[src][j];
    }
  }

  currentPage = constrain(currentPage, 0, max(0, getPageCount() - 1));
  selectedRow = -1;
  selectedSeries = -1;
}

int getPageCount() {
  if (viewCategories == null || viewCategories.length == 0) return 1;
  return int(ceil(viewCategories.length / float(pageSize)));
}

int getPageStart() {
  return currentPage * pageSize;
}

int getPageEnd() {
  return min(viewCategories.length, getPageStart() + pageSize);
}

boolean isSeriesVisible(int j) {
  return j >= 0 && j < seriesVisible.length && seriesVisible[j];
}

int getVisibleSeriesCount() {
  int count = 0;
  for (int i = 0; i < seriesVisible.length; i++) {
    if (seriesVisible[i]) count++;
  }
  return max(1, count);
}

float getCategoryVisibleTotal(int row) {
  float sum = 0;
  for (int j = 0; j < seriesNames.length; j++) {
    if (isSeriesVisible(j)) sum += viewValues[row][j];
  }
  return sum;
}

float getDisplayedValue(int row, int series) {
  if (chartMode != 2) return viewValues[row][series];
  float total = getCategoryVisibleTotal(row);
  if (total <= 0) return 0;
  return (viewValues[row][series] / total) * 100.0;
}

float getAxisMax(int start, int end) {
  if (chartMode == 2) return 100;

  float m = 0;

  if (chartMode == 0) {
    for (int i = start; i < end; i++) {
      for (int j = 0; j < seriesNames.length; j++) {
        if (!isSeriesVisible(j)) continue;
        m = max(m, viewValues[i][j]);
      }
    }
  } else {
    for (int i = start; i < end; i++) {
      m = max(m, getCategoryVisibleTotal(i));
    }
  }

  return max(1, niceCeil(m));
}

float niceCeil(float value) {
  if (value <= 0) return 1;
  float exp = floor(log(value) / log(10));
  float base = pow(10, exp);
  float f = value / base;

  float nice;
  if (f <= 1) nice = 1;
  else if (f <= 2) nice = 2;
  else if (f <= 5) nice = 5;
  else nice = 10;

  return nice * base;
}

float getVisibleAverageForPage(int start, int end) {
  if (chartMode == 2) return 0;

  float sum = 0;
  int count = 0;

  if (chartMode == 0) {
    for (int i = start; i < end; i++) {
      for (int j = 0; j < seriesNames.length; j++) {
        if (isSeriesVisible(j)) {
          sum += viewValues[i][j];
          count++;
        }
      }
    }
  } else {
    for (int i = start; i < end; i++) {
      sum += getCategoryVisibleTotal(i);
      count++;
    }
  }

  return count == 0 ? 0 : sum / count;
}

void drawAxesAndChart(int plotX, int plotY, int plotW, int plotH) {
  int start = getPageStart();
  int end = getPageEnd();
  int count = end - start;

  if (count <= 0) return;

  float axisMax = getAxisMax(start, end);
  float avg = getVisibleAverageForPage(start, end);

  visibleDataIndices = new int[count];
  barX = new int[count][seriesNames.length];
  barY = new int[count][seriesNames.length];
  barW = new int[count][seriesNames.length];
  barH = new int[count][seriesNames.length];

  int ticks = 5;

  stroke(axisColor);
  strokeWeight(1);
  line(plotX, plotY, plotX, plotY + plotH);
  line(plotX, plotY + plotH, plotX + plotW, plotY + plotH);

  for (int t = 0; t <= ticks; t++) {
    float v = map(t, 0, ticks, 0, axisMax);
    float yy = map(v, 0, axisMax, plotY + plotH, plotY);

    stroke(gridColor);
    line(plotX, yy, plotX + plotW, yy);

    fill(textColor);
    textAlign(RIGHT, CENTER);
    textSize(11);
    text(formatValue(v), plotX - 10, yy);
  }

  if (showTargetLine && chartMode != 2) {
    float ty = map(targetValue, 0, axisMax, plotY + plotH, plotY);
    stroke(targetLineColor);
    line(plotX, ty, plotX + plotW, ty);
    fill(targetLineColor);
    textAlign(LEFT, BOTTOM);
    text("Target", plotX + plotW - 40, ty - 2);
  }

  if (showAverageLine && chartMode != 2) {
    float ay = map(avg, 0, axisMax, plotY + plotH, plotY);
    stroke(avgLineColor);
    line(plotX, ay, plotX + plotW, ay);
    fill(avgLineColor);
    textAlign(LEFT, BOTTOM);
    text("Avg", plotX + plotW - 25, ay - 2);
  }

  fill(textColor);
  textAlign(CENTER, CENTER);
  textSize(20);
  text("Category", plotX + plotW * 0.5, height - 54);

  pushMatrix();
  translate(40, plotY + plotH * 0.5);
  rotate(-HALF_PI);
  text("Units", 0, 0);
  popMatrix();

  float groupW = plotW / float(count);
  float innerPad = groupW * 0.12;

  for (int local = 0; local < count; local++) {
    int row = start + local;
    visibleDataIndices[local] = row;

    float gx = plotX + local * groupW + innerPad;
    float gw = groupW - innerPad * 2;

    if (selectedRow == row) {
      noStroke();
      fill(darkMode ? color(255, 255, 255, 24) : color(0, 0, 0, 18));
      rect(gx - 4, plotY, gw + 8, plotH);
    }

    if (chartMode == 0) {
      int visibleCount = getVisibleSeriesCount();
      float gap = 3;
      float bw = (gw - gap * (visibleCount - 1)) / visibleCount;
      int slot = 0;

      for (int j = 0; j < seriesNames.length; j++) {
        if (!isSeriesVisible(j)) continue;

        float val = viewValues[row][j];
        float bh = map(val, 0, axisMax, 0, plotH);
        float bx = gx + slot * (bw + gap);
        float by = plotY + plotH - bh;

        int fillCol = resolveBarColor(row, j);
        drawBar(bx, by, bw, bh, fillCol);

        storeBarGeometry(local, j, bx, by, bw, bh);
        if (showValueLabels) drawBarValueLabel(formatValue(val), bx + bw * 0.5, by - 8);

        slot++;
      }
    } else {
      float accumulated = 0;

      for (int j = 0; j < seriesNames.length; j++) {
        if (!isSeriesVisible(j)) continue;

        float displayVal = chartMode == 1 ? viewValues[row][j] : getDisplayedValue(row, j);
        float bh = map(displayVal, 0, axisMax, 0, plotH);
        float by = plotY + plotH - bh - map(accumulated, 0, axisMax, 0, plotH);

        int fillCol = resolveBarColor(row, j);
        drawBar(gx, by, gw, bh, fillCol);

        storeBarGeometry(local, j, gx, by, gw, bh);
        if (showValueLabels && bh > 16) drawBarValueLabel(formatValue(displayVal), gx + gw * 0.5, by + 12);

        accumulated += displayVal;
      }
    }

    fill(textColor);
    textAlign(CENTER, TOP);
    textSize(12);
    text(viewCategories[row], gx + gw * 0.5, plotY + plotH + 8);
  }
}

void drawBar(float x, float y, float w, float h, int c) {
  stroke(axisColor);
  strokeWeight(1);
  fill(c);
  rect(x, y, w, h);
}

void storeBarGeometry(int localRow, int series, float x, float y, float w, float h) {
  barX[localRow][series] = round(x);
  barY[localRow][series] = round(y);
  barW[localRow][series] = round(w);
  barH[localRow][series] = round(h);
}

void drawBarValueLabel(String label, float x, float y) {
  fill(textColor);
  textAlign(CENTER, CENTER);
  textSize(10);
  text(label, x, y);
}

int resolveBarColor(int row, int series) {
  int base = palette[series % palette.length];

  if (selectedRow == row && selectedSeries == series) {
    return lighten(base, 36);
  }

  if (hoverRow == row && hoverSeries == series) {
    return lighten(base, 18);
  }

  return base;
}

int lighten(int c, int amt) {
  return color(
    min(255, int(red(c)) + amt),
    min(255, int(green(c)) + amt),
    min(255, int(blue(c)) + amt)
  );
}

void drawLegend(int x, int y) {
  int lineH = 22;
  int box = 12;
  int gap = 8;

  textSize(12);
  float maxW = 0;
  for (String s : seriesNames) {
    maxW = max(maxW, textWidth(s));
  }

  legendW = int(maxW) + 34;
  legendH = seriesNames.length * lineH + 16;
  legendX = x - legendW;
  legendY = y;
  legendRowY = new int[seriesNames.length];

  fill(panelFill);
  stroke(panelStroke);
  rect(legendX, legendY, legendW, legendH);

  for (int j = 0; j < seriesNames.length; j++) {
    int cy = legendY + 12 + j * lineH + 6;
    legendRowY[j] = cy;

    int swatchColor = isSeriesVisible(j) ? palette[j % palette.length] : (darkMode ? color(95) : color(210));

    noStroke();
    fill(swatchColor);
    rect(legendX + 10, cy - box / 2, box, box);

    stroke(axisColor);
    noFill();
    rect(legendX + 10, cy - box / 2, box, box);

    fill(isSeriesVisible(j) ? textColor : (darkMode ? color(160) : color(120)));
    textAlign(LEFT, CENTER);
    text(seriesNames[j], legendX + 10 + box + gap, cy);
  }
}

void drawDetailsPanel(int x, int y, int w, int h) {
  fill(panelFill);
  stroke(panelStroke);
  rect(x, y, w, h);

  fill(textColor);
  textAlign(LEFT, TOP);
  textSize(16);
  text("Analysis", x + 12, y + 12);

  textSize(12);
  int ty = y + 44;
  int lineH = 18;

  if (selectedRow >= 0 && selectedSeries >= 0) {
    text("Category:", x + 12, ty);
    ty += lineH;
    text(viewCategories[selectedRow], x + 12, ty);
    ty += lineH + 4;

    text("Series:", x + 12, ty);
    ty += lineH;
    text(seriesNames[selectedSeries], x + 12, ty);
    ty += lineH + 4;

    text("Value:", x + 12, ty);
    ty += lineH;
    text(formatValue(viewValues[selectedRow][selectedSeries]), x + 12, ty);
    ty += lineH + 4;

    text("Visible total:", x + 12, ty);
    ty += lineH;
    text(formatValue(getCategoryVisibleTotal(selectedRow)), x + 12, ty);
    ty += lineH + 12;
  } else {
    text("No bar selected.", x + 12, ty);
    ty += lineH + 12;
  }

  text("Current state", x + 12, ty);
  ty += 24;
  text("Page: " + (currentPage + 1) + " / " + getPageCount(), x + 12, ty);
  ty += 16;
  text("Sort: " + seriesNames[sortSeries] + " " + (sortDescending ? "DESC" : "ASC"), x + 12, ty);
  ty += 16;
  text("Top N: " + (useTopN ? topN : "off"), x + 12, ty);
  ty += 16;
  text("Chart: " + chartModeLabel(), x + 12, ty);
  ty += 16;
  text("Mode: " + (darkMode ? "Dark" : "Light"), x + 12, ty);
}

void drawStatusOverlay(int plotX, int plotY) {
  String[] lines = {
    "Page " + (currentPage + 1) + "/" + getPageCount(),
    "Sort: " + seriesNames[sortSeries] + " " + (sortDescending ? "DESC" : "ASC"),
    "Top N: " + (useTopN ? topN : "off"),
    "Theme: " + (darkMode ? "Dark" : "Light"),
    "Chart: " + chartModeLabel()
  };

  textSize(11);
  float maxW = 0;
  for (String s : lines) maxW = max(maxW, textWidth(s));

  int bw = int(maxW) + 18;
  int bh = lines.length * 15 + 14;
  int bx = plotX + 8;
  int by = plotY + 8;

  fill(panelFill);
  stroke(panelStroke);
  rect(bx, by, bw, bh);

  fill(textColor);
  textAlign(LEFT, TOP);
  int ty = by + 8;
  for (String s : lines) {
    text(s, bx + 8, ty);
    ty += 15;
  }
}

void drawHelpOverlay(int plotX, int plotY) {
  String[] lines = {
    "Controls",
    "1 grouped   2 stacked   3 100% stacked",
    "S sort series   A asc/desc   LEFT/RIGHT page",
    "T toggle Top-N   N set Top-N",
    "Click legend to show/hide series",
    "M light/dark   V value labels   F FPS",
    "H help   O status   P panel",
    "R reset selection"
  };

  textSize(11);
  float maxW = 0;
  for (String s : lines) maxW = max(maxW, textWidth(s));

  int bw = int(maxW) + 18;
  int bh = lines.length * 15 + 14;
  int bx = plotX + 8;
  int by = plotY;

  fill(panelFill);
  stroke(panelStroke);
  rect(bx, by, bw, bh);

  fill(textColor);
  textAlign(LEFT, TOP);

  int ty = by + 8;
  for (int i = 0; i < lines.length; i++) {
    if (i == 0) textSize(12);
    else textSize(11);
    text(lines[i], bx + 8, ty);
    ty += 15;
  }
}

void drawTopNInputOverlay(int plotX, int plotY, int plotW, int plotH) {
  int w = 260;
  int h = 90;
  int x = plotX + plotW / 2 - w / 2;
  int y = plotY + plotH / 2 - h / 2;

  fill(panelFill);
  stroke(panelStroke);
  rect(x, y, w, h);

  fill(textColor);
  textAlign(CENTER, TOP);
  textSize(14);
  text("Enter Top-N value", x + w / 2, y + 12);

  textSize(20);
  text(topNBuffer.length() == 0 ? "_" : topNBuffer, x + w / 2, y + 42);
}

String getTooltipText() {
  String category = viewCategories[hoverRow];
  String series = seriesNames[hoverSeries];
  float raw = viewValues[hoverRow][hoverSeries];
  float shown = getDisplayedValue(hoverRow, hoverSeries);

  if (chartMode == 2) {
    return category + " / " + series + ": " + formatValue(shown) + "%";
  }
  return category + " / " + series + ": " + formatValue(raw);
}

void drawTooltip(String msg, int x, int y) {
  textSize(12);
  float tw = textWidth(msg) + 16;
  int th = 26;

  fill(tooltipFill);
  stroke(tooltipStroke);
  rect(x, y, tw, th);

  fill(textColor);
  textAlign(LEFT, CENTER);
  text(msg, x + 8, y + th / 2);
}

String chartModeLabel() {
  if (chartMode == 0) return "Grouped";
  if (chartMode == 1) return "Stacked";
  return "100% Stacked";
}

String formatValue(float v) {
  if (abs(v - round(v)) < 0.001) return str(int(round(v)));
  return nf(v, 0, 1);
}

void updateHover() {
  hoverRow = -1;
  hoverSeries = -1;

  if (barX == null) return;

  for (int i = 0; i < barX.length; i++) {
    for (int j = 0; j < seriesNames.length; j++) {
      if (!isSeriesVisible(j)) continue;

      int x = barX[i][j];
      int y = barY[i][j];
      int w = barW[i][j];
      int h = barH[i][j];

      if (w <= 0 || h <= 0) continue;

      if (mouseX >= x && mouseX <= x + w && mouseY >= y && mouseY <= y + h) {
        hoverRow = visibleDataIndices[i];
        hoverSeries = j;
        return;
      }
    }
  }
}

void mousePressed() {
  if (handleLegendClick()) return;
  if (handleBarSelection()) return;

  selectedRow = -1;
  selectedSeries = -1;
}

boolean handleLegendClick() {
  if (mouseX < legendX || mouseX > legendX + legendW || mouseY < legendY || mouseY > legendY + legendH) {
    return false;
  }

  for (int j = 0; j < seriesNames.length; j++) {
    int cy = legendRowY[j];
    if (mouseY >= cy - 10 && mouseY <= cy + 10) {
      seriesVisible[j] = !seriesVisible[j];
      if (!anySeriesVisible()) seriesVisible[j] = true;
      selectedRow = -1;
      selectedSeries = -1;
      return true;
    }
  }
  return false;
}

boolean anySeriesVisible() {
  for (boolean v : seriesVisible) {
    if (v) return true;
  }
  return false;
}

boolean handleBarSelection() {
  if (barX == null) return false;

  for (int i = 0; i < barX.length; i++) {
    for (int j = 0; j < seriesNames.length; j++) {
      if (!isSeriesVisible(j)) continue;

      int x = barX[i][j];
      int y = barY[i][j];
      int w = barW[i][j];
      int h = barH[i][j];

      if (w <= 0 || h <= 0) continue;

      if (mouseX >= x && mouseX <= x + w && mouseY >= y && mouseY <= y + h) {
        selectedRow = visibleDataIndices[i];
        selectedSeries = j;
        return true;
      }
    }
  }
  return false;
}

void drawFPSOverlay() {
  if (!showFPS) return;

  fill(textColor);
  textAlign(LEFT, TOP);
  textSize(12);
  text("FPS: " + nf(frameRate, 0, 2), 8, 8);
}

void keyPressed() {
  if (topNInputMode) {
    if (key >= '0' && key <= '9') {
      topNBuffer += key;
    } else if (keyCode == BACKSPACE && topNBuffer.length() > 0) {
      topNBuffer = topNBuffer.substring(0, topNBuffer.length() - 1);
    } else if (keyCode == ENTER || keyCode == RETURN) {
      if (topNBuffer.length() > 0) {
        topN = max(1, int(topNBuffer));
        useTopN = true;
        rebuildView();
      }
      topNInputMode = false;
      topNBuffer = "";
    } else if (keyCode == ESC) {
      key = 0;
      topNInputMode = false;
      topNBuffer = "";
    }
    return;
  }

  if (key == '1') {
    chartMode = 0;
  } else if (key == '2') {
    chartMode = 1;
  } else if (key == '3') {
    chartMode = 2;
  } else if (key == 'a' || key == 'A') {
    sortDescending = !sortDescending;
    rebuildView();
  } else if (key == 's' || key == 'S') {
    sortSeries = (sortSeries + 1) % seriesNames.length;
    rebuildView();
  } else if (keyCode == RIGHT) {
    currentPage = min(currentPage + 1, getPageCount() - 1);
  } else if (keyCode == LEFT) {
    currentPage = max(currentPage - 1, 0);
  } else if (key == 't' || key == 'T') {
    useTopN = !useTopN;
    rebuildView();
  } else if (key == 'n' || key == 'N') {
    topNInputMode = true;
    topNBuffer = "";
  } else if (key == 'm' || key == 'M') {
    darkMode = !darkMode;
  } else if (key == 'h' || key == 'H') {
    showHelp = !showHelp;
  } else if (key == 'o' || key == 'O') {
    showStatus = !showStatus;
  } else if (key == 'p' || key == 'P') {
    showDetails = !showDetails;
  } else if (key == 'v' || key == 'V') {
    showValueLabels = !showValueLabels;
  } else if (key == 'f' || key == 'F') {
    showFPS = !showFPS;
  } else if (key == 'r' || key == 'R') {
    selectedRow = -1;
    selectedSeries = -1;
  }
}

void applyTheme() {
  if (!darkMode) {
    bgColor = color(246);
    axisColor = color(40);
    gridColor = color(210);
    textColor = color(20);
    panelFill = color(248, 248, 248, 240);
    panelStroke = color(180);
    tooltipFill = color(255, 252);
    tooltipStroke = color(40);
    targetLineColor = color(220, 60, 60);
    avgLineColor = color(60, 110, 220);

    palette = new int[] {
      color(31, 119, 180),
      color(230, 159, 0),
      color(0, 158, 115),
      color(213, 94, 0),
      color(204, 121, 167),
      color(86, 180, 233),
      color(240, 228, 66),
      color(0)
    };
  } else {
    bgColor = color(27, 31, 36);
    axisColor = color(224);
    gridColor = color(70);
    textColor = color(238);
    panelFill = color(40, 46, 54, 236);
    panelStroke = color(95);
    tooltipFill = color(34, 39, 46, 248);
    tooltipStroke = color(170);
    targetLineColor = color(255, 107, 107);
    avgLineColor = color(124, 198, 254);

    palette = new int[] {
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
}
