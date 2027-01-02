package com.mohanpednekar.puzzlemechanics.jigsaw.android;

import android.content.ClipData;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Rect;
import android.os.Build;
import android.os.Bundle;
import android.util.DisplayMetrics;
import android.view.DragEvent;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import android.widget.Button;

import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawLabels;
import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawViewportMath;
import com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawScene;

import java.util.List;
import java.util.Objects;

/**
 * Native Android {@link View} rendering the authoritative picture-jigsaw board
 * on a {@link Canvas}. Uses a single uniform scale for all placed pieces and
 * cells, clips each piece to the engine's exact {@code clipOutline}, and draws
 * the consumer's full {@link Bitmap} using the engine's exact
 * {@code sourceToScene} affine transform.
 *
 * <p>Supports tap-to-place, keyboard D-pad navigation, optional drag-and-drop,
 * and virtual accessibility nodes for every cell. Never decides move legality.
 */
public final class JigsawBoardView extends View {
    public interface CellListener {
        void onCellActivated(int cell);
        void onPieceDroppedOnCell(int pieceID, int cell);
    }

    private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint bitmapPaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
    private final Paint gridPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint outlinePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint focusPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path clipPath = new Path();
    private final Matrix drawMatrix = new Matrix();
    private final int[] screenLocation = new int[2];

    private PictureJigsawScene scene;
    private JigsawImageProvider imageProvider;
    private JigsawLabels labels = new JigsawLabels.Defaults();
    private JigsawStyle style = JigsawStyle.neutralDefaults();
    private CellListener cellListener;
    private JigsawViewportMath.FitTransform boardFit =
            new JigsawViewportMath.FitTransform(0f, 0f, 0f, 0f, 0f, 0f, 0f);
    private int focusedCell = 0;

    private final AccessibilityNodeProvider nodeProvider = new BoardAccessibilityProvider();

    public JigsawBoardView(Context context) {
        super(context);
        init();
    }

    private void init() {
        setFocusable(true);
        setFocusableInTouchMode(true);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_YES);
        gridPaint.setStyle(Paint.Style.STROKE);
        outlinePaint.setStyle(Paint.Style.STROKE);
        focusPaint.setStyle(Paint.Style.STROKE);
        applyStyle(style);
        setOnDragListener(new OnDragListener() {
            @Override
            public boolean onDrag(View v, DragEvent event) {
                return handleDragEvent(event);
            }
        });
    }

    public void setStyle(JigsawStyle nextStyle) {
        this.style = Objects.requireNonNull(nextStyle, "nextStyle");
        applyStyle(nextStyle);
        invalidate();
    }

    private void applyStyle(JigsawStyle s) {
        DisplayMetrics dm = getResources().getDisplayMetrics();
        float density = dm != null ? dm.density : 1f;
        gridPaint.setColor(s.gridLineColor);
        gridPaint.setStrokeWidth(Math.max(1f, s.strokeWidthDp * 0.75f * density));
        outlinePaint.setColor(s.pieceStrokeColor);
        outlinePaint.setStrokeWidth(Math.max(1f, s.strokeWidthDp * density));
        focusPaint.setColor(s.focusStrokeColor);
        focusPaint.setStrokeWidth(Math.max(2f, s.selectedStrokeWidthDp * density));
    }

    public void setImageProvider(JigsawImageProvider provider) {
        this.imageProvider = provider;
        invalidate();
    }

    public void setLabels(JigsawLabels nextLabels) {
        this.labels = Objects.requireNonNull(nextLabels, "nextLabels");
        updateBoardDescription();
        invalidate();
    }

    public void setCellListener(CellListener listener) {
        this.cellListener = listener;
    }

    public void setScene(PictureJigsawScene nextScene) {
        this.scene = nextScene;
        if (nextScene != null) {
            int maxCells = nextScene.getRows() * nextScene.getColumns();
            if (focusedCell < 0 || focusedCell >= maxCells) {
                focusedCell = 0;
            }
        }
        recomputeFit();
        updateBoardDescription();
        requestLayout();
        invalidate();
    }

    private void updateBoardDescription() {
        if (scene == null) {
            setContentDescription(labels.boardDescription(null, 0, 0, 0, 0, false));
            return;
        }
        int total = scene.getRows() * scene.getColumns();
        String pictureDesc = imageProvider != null ? imageProvider.getPictureDescription() : null;
        setContentDescription(labels.boardDescription(
                pictureDesc, scene.getRows(), scene.getColumns(),
                scene.getPlaced().size(), total, scene.isSolved()));
    }

    @Override
    protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
        int widthSize = MeasureSpec.getSize(widthMeasureSpec);
        int widthMode = MeasureSpec.getMode(widthMeasureSpec);
        int heightSize = MeasureSpec.getSize(heightMeasureSpec);
        int heightMode = MeasureSpec.getMode(heightMeasureSpec);

        float ratio = 1f;
        if (scene != null && scene.getPictureHeight() > 0) {
            ratio = (float) scene.getPictureWidth() / (float) scene.getPictureHeight();
        }
        int padX = getPaddingLeft() + getPaddingRight();
        int padY = getPaddingTop() + getPaddingBottom();

        int measuredW;
        int measuredH;
        if (widthMode == MeasureSpec.EXACTLY && heightMode == MeasureSpec.EXACTLY) {
            measuredW = widthSize;
            measuredH = heightSize;
        } else if (widthMode == MeasureSpec.EXACTLY) {
            measuredW = widthSize;
            int contentW = Math.max(0, measuredW - padX);
            int desiredH = Math.round(contentW / ratio) + padY;
            measuredH = (heightMode == MeasureSpec.AT_MOST) ? Math.min(desiredH, heightSize) : desiredH;
        } else if (heightMode == MeasureSpec.EXACTLY) {
            measuredH = heightSize;
            int contentH = Math.max(0, measuredH - padY);
            int desiredW = Math.round(contentH * ratio) + padX;
            measuredW = (widthMode == MeasureSpec.AT_MOST) ? Math.min(desiredW, widthSize) : desiredW;
        } else {
            int fallback = Math.round(280f * getResources().getDisplayMetrics().density);
            int maxW = (widthMode == MeasureSpec.AT_MOST) ? Math.min(fallback, widthSize) : fallback;
            int maxH = (heightMode == MeasureSpec.AT_MOST) ? Math.min(fallback, heightSize) : fallback;
            float contentW = Math.max(0, maxW - padX);
            float contentH = Math.max(0, maxH - padY);
            if (contentW / ratio <= contentH) {
                measuredW = maxW;
                measuredH = Math.round(contentW / ratio) + padY;
            } else {
                measuredH = maxH;
                measuredW = Math.round(contentH * ratio) + padX;
            }
        }
        setMeasuredDimension(measuredW, measuredH);
    }

    @Override
    protected void onSizeChanged(int w, int h, int oldw, int oldh) {
        super.onSizeChanged(w, h, oldw, oldh);
        recomputeFit();
    }

    private void recomputeFit() {
        if (scene == null) {
            boardFit = new JigsawViewportMath.FitTransform(0f, 0f, 0f, 0f, 0f, 0f, 0f);
            return;
        }
        float padPx = style.boardPaddingDp * getResources().getDisplayMetrics().density;
        float left = getPaddingLeft() + padPx;
        float top = getPaddingTop() + padPx;
        float innerW = Math.max(0f, getWidth() - getPaddingLeft() - getPaddingRight() - padPx * 2f);
        float innerH = Math.max(0f, getHeight() - getPaddingTop() - getPaddingBottom() - padPx * 2f);
        boardFit = JigsawViewportMath.fitBoard(scene, left, top, innerW, innerH);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        canvas.drawColor(style.boardBackgroundColor);
        if (scene == null || boardFit.isEmpty()) {
            return;
        }

        int rows = scene.getRows();
        int cols = scene.getColumns();
        float cellW = (boardFit.getRight() - boardFit.getLeft()) / cols;
        float cellH = (boardFit.getBottom() - boardFit.getTop()) / rows;

        // Draw empty board slot background and grid lines.
        fillPaint.setStyle(Paint.Style.FILL);
        fillPaint.setColor(style.emptyCellColor);
        canvas.drawRect(boardFit.getLeft(), boardFit.getTop(),
                boardFit.getRight(), boardFit.getBottom(), fillPaint);

        for (int r = 0; r <= rows; r++) {
            float y = boardFit.getTop() + r * cellH;
            canvas.drawLine(boardFit.getLeft(), y, boardFit.getRight(), y, gridPaint);
        }
        for (int c = 0; c <= cols; c++) {
            float x = boardFit.getLeft() + c * cellW;
            canvas.drawLine(x, boardFit.getTop(), x, boardFit.getBottom(), gridPaint);
        }

        // Draw each accepted piece clipped to the engine's exact board-absolute outline.
        Bitmap picture = safeBitmap();
        int pictureW = scene.getPictureWidth();
        int pictureH = scene.getPictureHeight();
        List<PictureJigsawScene.Drawing> placed = scene.getPlaced();
        for (int i = 0; i < placed.size(); i++) {
            PictureJigsawScene.Drawing drawing = placed.get(i);
            buildClipPath(clipPath, drawing.getClipOutline(), boardFit);
            canvas.save();
            canvas.clipPath(clipPath);
            if (picture != null) {
                float[] values = JigsawViewportMath.composeImageMatrix(
                        picture.getWidth(), picture.getHeight(),
                        pictureW, pictureH,
                        drawing.getSourceToScene(),
                        boardFit);
                drawMatrix.setValues(values);
                canvas.drawBitmap(picture, drawMatrix, bitmapPaint);
            } else {
                fillPaint.setColor(style.pieceFallbackColor);
                canvas.drawPath(clipPath, fillPaint);
            }
            canvas.restore();
            canvas.drawPath(clipPath, outlinePaint);
        }

        // Draw visible focus indicator for keyboard/D-pad cell navigation.
        if (isFocused() && !scene.isSolved()) {
            int r = focusedCell / cols;
            int c = focusedCell % cols;
            float left = boardFit.getLeft() + c * cellW;
            float top = boardFit.getTop() + r * cellH;
            canvas.drawRect(left, top, left + cellW, top + cellH, focusPaint);
        }
    }

    static void buildClipPath(Path path,
                              List<PictureJigsawScene.Point> outline,
                              JigsawViewportMath.FitTransform fit) {
        path.reset();
        if (outline.isEmpty()) {
            return;
        }
        PictureJigsawScene.Point first = outline.get(0);
        path.moveTo(fit.mapX(first.getX()), fit.mapY(first.getY()));
        for (int i = 1; i < outline.size(); i++) {
            PictureJigsawScene.Point pt = outline.get(i);
            path.lineTo(fit.mapX(pt.getX()), fit.mapY(pt.getY()));
        }
        path.close();
    }

    private Bitmap safeBitmap() {
        if (imageProvider == null) {
            return null;
        }
        Bitmap bitmap = imageProvider.getFullPicture();
        if (bitmap == null || bitmap.isRecycled()
                || bitmap.getWidth() <= 0 || bitmap.getHeight() <= 0) {
            return null;
        }
        return bitmap;
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        if (scene == null || scene.isSolved() || boardFit.isEmpty()) {
            return super.onTouchEvent(event);
        }
        int action = event.getActionMasked();
        if (action == MotionEvent.ACTION_DOWN) {
            return true;
        }
        if (action == MotionEvent.ACTION_UP) {
            int cell = JigsawViewportMath.cellAtPoint(
                    boardFit, scene.getRows(), scene.getColumns(), event.getX(), event.getY());
            if (cell >= 0) {
                focusedCell = cell;
                invalidate();
                performClick();
                if (cellListener != null) {
                    cellListener.onCellActivated(cell);
                }
                return true;
            }
        }
        return super.onTouchEvent(event);
    }

    @Override
    public boolean performClick() {
        return super.performClick();
    }

    @Override
    public boolean onKeyDown(int keyCode, KeyEvent event) {
        if (scene == null || scene.isSolved()) {
            return super.onKeyDown(keyCode, event);
        }
        int rows = scene.getRows();
        int cols = scene.getColumns();
        int r = focusedCell / cols;
        int c = focusedCell % cols;
        switch (keyCode) {
            case KeyEvent.KEYCODE_DPAD_LEFT:
                if (c > 0) { focusedCell = r * cols + (c - 1); invalidate(); return true; }
                return super.onKeyDown(keyCode, event);
            case KeyEvent.KEYCODE_DPAD_RIGHT:
                if (c + 1 < cols) { focusedCell = r * cols + (c + 1); invalidate(); return true; }
                return super.onKeyDown(keyCode, event);
            case KeyEvent.KEYCODE_DPAD_UP:
                if (r > 0) { focusedCell = (r - 1) * cols + c; invalidate(); return true; }
                return super.onKeyDown(keyCode, event);
            case KeyEvent.KEYCODE_DPAD_DOWN:
                if (r + 1 < rows) { focusedCell = (r + 1) * cols + c; invalidate(); return true; }
                return super.onKeyDown(keyCode, event);
            case KeyEvent.KEYCODE_DPAD_CENTER:
            case KeyEvent.KEYCODE_ENTER:
            case KeyEvent.KEYCODE_SPACE:
                if (cellListener != null) {
                    cellListener.onCellActivated(focusedCell);
                    return true;
                }
                return super.onKeyDown(keyCode, event);
            default:
                return super.onKeyDown(keyCode, event);
        }
    }

    private boolean handleDragEvent(DragEvent event) {
        if (scene == null || scene.isSolved() || cellListener == null) {
            return false;
        }
        switch (event.getAction()) {
            case DragEvent.ACTION_DRAG_STARTED:
                return event.getClipDescription() != null
                        && event.getClipDescription().hasMimeType("text/plain");
            case DragEvent.ACTION_DRAG_ENTERED:
            case DragEvent.ACTION_DRAG_LOCATION:
                return true;
            case DragEvent.ACTION_DROP:
                ClipData clipData = event.getClipData();
                if (clipData == null || clipData.getItemCount() == 0) {
                    return false;
                }
                CharSequence text = clipData.getItemAt(0).getText();
                if (text == null) {
                    return false;
                }
                final int pieceID;
                try {
                    pieceID = Integer.parseInt(text.toString());
                } catch (NumberFormatException e) {
                    return false;
                }
                int cell = JigsawViewportMath.cellAtPoint(
                        boardFit, scene.getRows(), scene.getColumns(), event.getX(), event.getY());
                if (cell < 0 || pieceID < 0) {
                    return false;
                }
                cellListener.onPieceDroppedOnCell(pieceID, cell);
                return true;
            default:
                return true;
        }
    }

    @Override
    protected void onFocusChanged(boolean gainFocus, int direction, Rect previouslyFocusedRect) {
        super.onFocusChanged(gainFocus, direction, previouslyFocusedRect);
        invalidate();
    }

    @Override
    public AccessibilityNodeProvider getAccessibilityNodeProvider() {
        return nodeProvider;
    }

    private final class BoardAccessibilityProvider extends AccessibilityNodeProvider {
        @SuppressWarnings("deprecation")
        private AccessibilityNodeInfo obtainNode(View host) {
            if (Build.VERSION.SDK_INT >= 33) {
                return new AccessibilityNodeInfo(host);
            }
            return AccessibilityNodeInfo.obtain(host);
        }

        @SuppressWarnings("deprecation")
        private AccessibilityNodeInfo obtainVirtualNode(View host, int virtualViewId) {
            if (Build.VERSION.SDK_INT >= 33) {
                return new AccessibilityNodeInfo(host, virtualViewId);
            }
            return AccessibilityNodeInfo.obtain(host, virtualViewId);
        }

        @SuppressWarnings("deprecation")
        private void applyLegacyBoundsInParent(AccessibilityNodeInfo info, Rect rect) {
            if (Build.VERSION.SDK_INT < 29) {
                info.setBoundsInParent(rect);
            }
        }

        @Override
        public AccessibilityNodeInfo createAccessibilityNodeInfo(int virtualViewId) {
            if (scene == null) {
                return null;
            }
            int rows = scene.getRows();
            int cols = scene.getColumns();
            int cellCount = rows * cols;
            if (virtualViewId == HOST_VIEW_ID) {
                AccessibilityNodeInfo info = obtainNode(JigsawBoardView.this);
                onInitializeAccessibilityNodeInfo(info);
                info.setContentDescription(getContentDescription());
                for (int i = 0; i < cellCount; i++) {
                    info.addChild(JigsawBoardView.this, i + 1);
                }
                return info;
            }
            int cell = virtualViewId - 1;
            if (cell < 0 || cell >= cellCount) {
                return null;
            }
            int r = cell / cols;
            int c = cell % cols;
            Integer occupyingPiece = scene.getCells().get(cell);
            boolean hasSelection = scene.getSelection() != null;
            boolean canPlace = occupyingPiece == null && hasSelection && !scene.isSolved();

            AccessibilityNodeInfo info = obtainVirtualNode(JigsawBoardView.this, virtualViewId);
            info.setPackageName(getContext().getPackageName());
            info.setParent(JigsawBoardView.this);
            info.setSource(JigsawBoardView.this, virtualViewId);
            info.setClassName(Button.class.getName());
            info.setEnabled(true);
            info.setVisibleToUser(true);
            info.setClickable(canPlace);
            if (occupyingPiece == null) {
                info.setContentDescription(labels.emptyCellDescription(r, c, hasSelection));
            } else {
                info.setContentDescription(labels.occupiedCellDescription(r, c, occupyingPiece.intValue()));
            }
            if (canPlace) {
                info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK);
            }
            info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_ACCESSIBILITY_FOCUS);
            info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLEAR_ACCESSIBILITY_FOCUS);

            if (!boardFit.isEmpty()) {
                float cellW = (boardFit.getRight() - boardFit.getLeft()) / cols;
                float cellH = (boardFit.getBottom() - boardFit.getTop()) / rows;
                int localL = Math.round(boardFit.getLeft() + c * cellW);
                int localT = Math.round(boardFit.getTop() + r * cellH);
                int localR = Math.round(localL + cellW);
                int localB = Math.round(localT + cellH);
                applyLegacyBoundsInParent(info, new Rect(localL, localT, localR, localB));
                getLocationOnScreen(screenLocation);
                info.setBoundsInScreen(new Rect(
                        screenLocation[0] + localL, screenLocation[1] + localT,
                        screenLocation[0] + localR, screenLocation[1] + localB));
            }
            return info;
        }

        @Override
        public boolean performAction(int virtualViewId, int action, Bundle arguments) {
            if (scene == null) {
                return false;
            }
            if (virtualViewId == HOST_VIEW_ID) {
                return performAccessibilityAction(action, arguments);
            }
            int cell = virtualViewId - 1;
            int cellCount = scene.getRows() * scene.getColumns();
            if (cell < 0 || cell >= cellCount) {
                return false;
            }
            if (action == AccessibilityNodeInfo.ACTION_CLICK) {
                boolean canPlace = scene.getCells().get(cell) == null
                        && scene.getSelection() != null
                        && !scene.isSolved();
                if (canPlace && cellListener != null) {
                    cellListener.onCellActivated(cell);
                    return true;
                }
                return false;
            }
            return false;
        }
    }
}
