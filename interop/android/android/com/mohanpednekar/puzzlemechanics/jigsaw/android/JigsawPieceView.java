package com.mohanpednekar.puzzlemechanics.jigsaw.android;

import android.content.ClipData;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Path;
import android.util.DisplayMetrics;
import android.view.View;

import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawLabels;
import com.mohanpednekar.puzzlemechanics.jigsaw.JigsawViewportMath;
import com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawScene;

import java.util.Objects;

/**
 * Native Android {@link View} rendering a single tray piece from
 * {@link PictureJigsawScene.Drawing}. Fits {@code drawing.bounds} uniformly so
 * protruding interlocking tabs are never clipped by tile boundaries.
 */
public final class JigsawPieceView extends View {
    private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint bitmapPaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
    private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path clipPath = new Path();
    private final Matrix drawMatrix = new Matrix();

    private PictureJigsawScene.Drawing drawing;
    private Object dragContext;
    private int pictureWidth;
    private int pictureHeight;
    private boolean canRotate;
    private boolean pieceSelected;
    private JigsawImageProvider imageProvider;
    private JigsawLabels labels = new JigsawLabels.Defaults();
    private JigsawStyle style = JigsawStyle.neutralDefaults();

    public JigsawPieceView(Context context) {
        super(context);
        setFocusable(true);
        setClickable(true);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_YES);
        strokePaint.setStyle(Paint.Style.STROKE);
        setOnLongClickListener(new OnLongClickListener() {
            @Override
            public boolean onLongClick(View v) {
                if (drawing == null || dragContext == null) {
                    return false;
                }
                ClipData data = ClipData.newPlainText("pieceID", Integer.toString(drawing.getPieceID()));
                return startDragAndDrop(data, new DragShadowBuilder(v), dragContext, 0);
            }
        });
    }

    public void bind(PictureJigsawScene.Drawing nextDrawing,
                     int nextPictureWidth,
                     int nextPictureHeight,
                     boolean selected,
                     boolean rotationAllowed,
                     JigsawImageProvider provider,
                     JigsawLabels nextLabels,
                     JigsawStyle nextStyle) {
        this.drawing = Objects.requireNonNull(nextDrawing, "nextDrawing");
        this.pictureWidth = nextPictureWidth;
        this.pictureHeight = nextPictureHeight;
        this.pieceSelected = selected;
        this.canRotate = rotationAllowed;
        this.imageProvider = provider;
        this.labels = Objects.requireNonNull(nextLabels, "nextLabels");
        this.style = Objects.requireNonNull(nextStyle, "nextStyle");
        setSelected(selected);
        setBackgroundColor(style.trayTileBackgroundColor);
        setContentDescription(labels.trayPieceDescription(nextDrawing, selected, rotationAllowed));
        invalidate();
    }

    /** Token shared with the current board render; stale or external drags are refused. */
    public void setDragContext(Object context) { dragContext = context; }

    public int getPieceID() {
        return drawing != null ? drawing.getPieceID() : -1;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        if (drawing == null || pictureWidth <= 0 || pictureHeight <= 0) {
            return;
        }
        DisplayMetrics dm = getResources().getDisplayMetrics();
        float density = dm != null ? dm.density : 1f;
        float padPx = Math.max(4f, 6f * density);
        float innerW = Math.max(0f, getWidth() - getPaddingLeft() - getPaddingRight() - padPx * 2f);
        float innerH = Math.max(0f, getHeight() - getPaddingTop() - getPaddingBottom() - padPx * 2f);
        JigsawViewportMath.FitTransform fit = JigsawViewportMath.fitDrawingBounds(
                drawing.getBounds(), getPaddingLeft() + padPx, getPaddingTop() + padPx, innerW, innerH);
        if (fit.isEmpty()) {
            return;
        }

        JigsawBoardView.buildClipPath(clipPath, drawing.getClipOutline(), fit);
        canvas.save();
        canvas.clipPath(clipPath);
        Bitmap picture = safeBitmap();
        if (picture != null) {
            float[] values = JigsawViewportMath.composeImageMatrix(
                    picture.getWidth(), picture.getHeight(),
                    pictureWidth, pictureHeight,
                    drawing.getSourceToScene(),
                    fit);
            drawMatrix.setValues(values);
            canvas.drawBitmap(picture, drawMatrix, bitmapPaint);
        } else {
            fillPaint.setStyle(Paint.Style.FILL);
            fillPaint.setColor(style.pieceFallbackColor);
            canvas.drawPath(clipPath, fillPaint);
        }
        canvas.restore();

        strokePaint.setColor(pieceSelected ? style.selectedStrokeColor : style.pieceStrokeColor);
        strokePaint.setStrokeWidth(Math.max(1f,
                (pieceSelected ? style.selectedStrokeWidthDp : style.strokeWidthDp) * density));
        canvas.drawPath(clipPath, strokePaint);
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
}
