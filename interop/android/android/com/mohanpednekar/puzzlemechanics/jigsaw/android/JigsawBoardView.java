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
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityManager;
import android.view.accessibility.AccessibilityNodeProvider;
import android.widget.Button;

import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawLabels;
import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawViewportMath;
import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawVirtualFocus;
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
    private PictureJigsawScene touchScene;
    private Object dragContext;
    private JigsawImageProvider imageProvider;
    private JigsawLabels labels = new JigsawLabels.Defaults();
    private JigsawStyle style = JigsawStyle.neutralDefaults();
    private CellListener cellListener;
    private JigsawViewportMath.FitTransform boardFit =
            new JigsawViewportMath.FitTransform(0f, 0f, 0f, 0f, 0f, 0f, 0f);
    private int focusedCell = 0;
    private final JigsawVirtualFocus virtualFocus = new JigsawVirtualFocus();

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
        recomputeFit();
        invalidateVirtualCells();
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
        updateBoardDescription();
        invalidateVirtualCells();
        invalidate();
    }

    public void setLabels(JigsawLabels nextLabels) {
        this.labels = Objects.requireNonNull(nextLabels, "nextLabels");
        updateBoardDescription();
        invalidateVirtualCells();
        invalidate();
    }

    public void setCellListener(CellListener listener) {
        this.cellListener = listener;
    }

    public void setDragContext(Object context) { dragContext = context; }

    public void setScene(PictureJigsawScene nextScene) {
        if (scene != null && (nextScene == null || scene.getRows() != nextScene.getRows()
                || scene.getColumns() != nextScene.getColumns())) clearVirtualFocus();
        this.scene = nextScene;
        touchScene = null;
        dragContext = null;
        if (nextScene != null) {
            int maxCells = nextScene.getRows() * nextScene.getColumns();
            if (focusedCell < 0 || focusedCell >= maxCells) {
                focusedCell = 0;
            }
        }
        recomputeFit();
        updateBoardDescription();
        requestLayout();
        invalidateVirtualCells();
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
        invalidateVirtualCells();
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
        if ((isFocused() && !scene.isSolved()) || virtualFocus.accessibilityCell() >= 0) {
            int highlighted = virtualFocus.accessibilityCell() >= 0 ? virtualFocus.accessibilityCell() : focusedCell;
            int r = highlighted / cols;
            int c = highlighted % cols;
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
            touchScene = scene;
            return true;
        }
        if (action == MotionEvent.ACTION_CANCEL) touchScene = null;
        if (action == MotionEvent.ACTION_UP) {
            boolean sameScene=touchScene==scene;
            touchScene=null;
            if(!sameScene)return false;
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
                if (c > 0) { moveKeyboardFocus(r * cols + (c - 1)); return true; }
                return super.onKeyDown(keyCode, event);
            case KeyEvent.KEYCODE_DPAD_RIGHT:
                if (c + 1 < cols) { moveKeyboardFocus(r * cols + (c + 1)); return true; }
                return super.onKeyDown(keyCode, event);
            case KeyEvent.KEYCODE_DPAD_UP:
                if (r > 0) { moveKeyboardFocus((r - 1) * cols + c); return true; }
                return super.onKeyDown(keyCode, event);
            case KeyEvent.KEYCODE_DPAD_DOWN:
                if (r + 1 < rows) { moveKeyboardFocus((r + 1) * cols + c); return true; }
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

    private void moveKeyboardFocus(int cell) {
        focusedCell=cell;
        if(isFocused())sendVirtualEvent(cell,AccessibilityEvent.TYPE_VIEW_FOCUSED);
        invalidate();
    }

    private boolean handleDragEvent(DragEvent event) {
        if (scene == null || scene.isSolved() || cellListener == null || dragContext == null
                || event.getLocalState() != dragContext) {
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

    private AccessibilityManager accessibilityManager() {
        return (AccessibilityManager) getContext().getSystemService(Context.ACCESSIBILITY_SERVICE);
    }

    /** Clip to actually visible board area, including ancestor clipping/scroll. */
    private Rect visibleCellBounds(int cell) {
        if (scene == null || boardFit.isEmpty() || cell < 0
                || cell >= scene.getRows() * scene.getColumns() || !isShown()
                || getWindowVisibility() != VISIBLE) return null;
        int row = cell / scene.getColumns(), col = cell % scene.getColumns();
        float cellW = (boardFit.getRight() - boardFit.getLeft()) / scene.getColumns();
        float cellH = (boardFit.getBottom() - boardFit.getTop()) / scene.getRows();
        Rect rect = new Rect((int)Math.floor(boardFit.getLeft()+col*cellW),
                (int)Math.floor(boardFit.getTop()+row*cellH),
                (int)Math.ceil(boardFit.getLeft()+(col+1)*cellW),
                (int)Math.ceil(boardFit.getTop()+(row+1)*cellH));
        Rect visible = new Rect();
        return getLocalVisibleRect(visible) && rect.intersect(visible) && !rect.isEmpty() ? rect : null;
    }

    private CharSequence cellDescription(int cell) {
        if (scene == null || cell < 0 || cell >= scene.getCells().size()) return "";
        int row=cell/scene.getColumns(), col=cell%scene.getColumns();
        Integer piece=scene.getCells().get(cell);
        return piece==null?labels.emptyCellDescription(row,col,scene.getSelection()!=null):
                labels.occupiedCellDescription(row,col,piece.intValue());
    }

    @SuppressWarnings("deprecation")
    private boolean sendVirtualEvent(int cell, int type) {
        AccessibilityManager manager=accessibilityManager();
        if(cell<0||manager==null||!manager.isEnabled()||getParent()==null)return false;
        AccessibilityEvent event=AccessibilityEvent.obtain(type);
        event.setPackageName(getContext().getPackageName());
        event.setClassName(Button.class.getName());
        event.setSource(this,cell+1);
        event.setContentDescription(cellDescription(cell));
        event.setEnabled(true);
        return getParent().requestSendAccessibilityEvent(this,event);
    }

    private void clearVirtualFocus() {
        int old=virtualFocus.accessibilityCell(), hover=virtualFocus.hoverCell();
        if(virtualFocus.clearAccessibility(old))sendVirtualEvent(old,AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED);
        if(virtualFocus.setHover(JigsawVirtualFocus.NONE))sendVirtualEvent(hover,AccessibilityEvent.TYPE_VIEW_HOVER_EXIT);
    }
    private void invalidateVirtualCells() {
        int focused=virtualFocus.accessibilityCell(), hover=virtualFocus.hoverCell();
        if(focused>=0&&visibleCellBounds(focused)==null&&virtualFocus.clearAccessibility(focused))
            sendVirtualEvent(focused,AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED);
        if(hover>=0&&visibleCellBounds(hover)==null&&virtualFocus.setHover(JigsawVirtualFocus.NONE))
            sendVirtualEvent(hover,AccessibilityEvent.TYPE_VIEW_HOVER_EXIT);
        sendAccessibilityEvent(AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED);
    }

    @Override
    public boolean dispatchHoverEvent(MotionEvent event) {
        AccessibilityManager manager=accessibilityManager();
        if(manager==null||!manager.isEnabled()||!manager.isTouchExplorationEnabled()||scene==null)
            return super.dispatchHoverEvent(event);
        int previous=virtualFocus.hoverCell(), next=JigsawVirtualFocus.NONE;
        switch(event.getActionMasked()){
            case MotionEvent.ACTION_HOVER_ENTER:
            case MotionEvent.ACTION_HOVER_MOVE:
                int cell=JigsawViewportMath.cellAtPoint(boardFit,scene.getRows(),scene.getColumns(),event.getX(),event.getY());
                Rect bounds=visibleCellBounds(cell);
                if(bounds!=null&&bounds.contains((int)event.getX(),(int)event.getY()))next=cell;
                break;
            case MotionEvent.ACTION_HOVER_EXIT:
                break;
            default:return super.dispatchHoverEvent(event);
        }
        if(virtualFocus.setHover(next)){
            if(previous>=0)sendVirtualEvent(previous,AccessibilityEvent.TYPE_VIEW_HOVER_EXIT);
            if(next>=0)sendVirtualEvent(next,AccessibilityEvent.TYPE_VIEW_HOVER_ENTER);
        }
        return previous>=0||next>=0||super.dispatchHoverEvent(event);
    }

    @Override
    protected void onDetachedFromWindow() {
        clearVirtualFocus();
        super.onDetachedFromWindow();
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
            if (virtualViewId == HOST_VIEW_ID) {
                AccessibilityNodeInfo info = obtainNode(JigsawBoardView.this);
                onInitializeAccessibilityNodeInfo(info);
                info.setContentDescription(getContentDescription());
                if(scene!=null)for (int i = 0; i < scene.getCells().size(); i++) {
                    info.addChild(JigsawBoardView.this, i + 1);
                }
                return info;
            }
            if(scene==null)return null;
            int rows=scene.getRows(), cols=scene.getColumns(), cellCount=rows*cols;
            int cell = virtualViewId - 1;
            if (cell < 0 || cell >= cellCount) {
                return null;
            }
            int r = cell / cols;
            int c = cell % cols;
            Integer occupyingPiece = scene.getCells().get(cell);
            boolean hasSelection = scene.getSelection() != null;
            Rect bounds = visibleCellBounds(cell);
            boolean visible = bounds != null;
            boolean canPlace = visible && occupyingPiece == null && hasSelection && !scene.isSolved();

            AccessibilityNodeInfo info = obtainVirtualNode(JigsawBoardView.this, virtualViewId);
            info.setPackageName(getContext().getPackageName());
            info.setParent(JigsawBoardView.this);
            info.setSource(JigsawBoardView.this, virtualViewId);
            info.setClassName(Button.class.getName());
            info.setEnabled(true);
            info.setVisibleToUser(visible);
            info.setFocusable(visible);
            info.setFocused(visible&&isFocused()&&focusedCell==cell);
            info.setAccessibilityFocused(virtualFocus.accessibilityCell()==cell);
            info.setClickable(canPlace);
            if (occupyingPiece == null) {
                info.setContentDescription(labels.emptyCellDescription(r, c, hasSelection));
            } else {
                info.setContentDescription(labels.occupiedCellDescription(r, c, occupyingPiece.intValue()));
            }
            if (canPlace) {
                info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK);
            }
            if (virtualFocus.accessibilityCell()==cell) {
                info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLEAR_ACCESSIBILITY_FOCUS);
            } else if (visible) {
                info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_ACCESSIBILITY_FOCUS);
            }
            if (visible) {
                info.addAction(isFocused()&&focusedCell==cell
                        ?AccessibilityNodeInfo.AccessibilityAction.ACTION_CLEAR_FOCUS
                        :AccessibilityNodeInfo.AccessibilityAction.ACTION_FOCUS);
                applyLegacyBoundsInParent(info,bounds);
                getLocationOnScreen(screenLocation);
                Rect screen=new Rect(bounds);
                screen.offset(screenLocation[0],screenLocation[1]);
                info.setBoundsInScreen(screen);
            }
            return info;
        }

        @Override
        public AccessibilityNodeInfo findFocus(int focus) {
            int cell=focus==AccessibilityNodeInfo.FOCUS_ACCESSIBILITY?virtualFocus.accessibilityCell()
                    :focus==AccessibilityNodeInfo.FOCUS_INPUT&&isFocused()?focusedCell:JigsawVirtualFocus.NONE;
            return cell>=0&&visibleCellBounds(cell)!=null?createAccessibilityNodeInfo(cell+1):null;
        }

        @Override
        public boolean performAction(int virtualViewId, int action, Bundle arguments) {
            if (virtualViewId == HOST_VIEW_ID) return performAccessibilityAction(action, arguments);
            if (scene == null) return false;
            int cell = virtualViewId - 1;
            int cellCount = scene.getRows() * scene.getColumns();
            if (cell < 0 || cell >= cellCount) {
                return false;
            }
            if(action==AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS){
                AccessibilityManager manager=accessibilityManager();
                if(manager==null||!manager.isEnabled()||!manager.isTouchExplorationEnabled())return false;
                int old=virtualFocus.accessibilityCell();
                if(!virtualFocus.requestAccessibility(cell,visibleCellBounds(cell)!=null))return false;
                if(old>=0)sendVirtualEvent(old,AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED);
                sendVirtualEvent(cell,AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUSED);
                invalidate();return true;
            }
            if(action==AccessibilityNodeInfo.ACTION_CLEAR_ACCESSIBILITY_FOCUS){
                if(!virtualFocus.clearAccessibility(cell))return false;
                sendVirtualEvent(cell,AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED);
                invalidate();return true;
            }
            if(action==AccessibilityNodeInfo.ACTION_FOCUS){
                if(visibleCellBounds(cell)==null||(isFocused()&&focusedCell==cell)||!requestFocus())return false;
                focusedCell=cell;sendVirtualEvent(cell,AccessibilityEvent.TYPE_VIEW_FOCUSED);invalidate();return true;
            }
            if(action==AccessibilityNodeInfo.ACTION_CLEAR_FOCUS){
                if(!isFocused()||focusedCell!=cell)return false;
                clearFocus();invalidate();return true;
            }
            if (action == AccessibilityNodeInfo.ACTION_CLICK) {
                boolean canPlace = visibleCellBounds(cell)!=null && scene.getCells().get(cell) == null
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
