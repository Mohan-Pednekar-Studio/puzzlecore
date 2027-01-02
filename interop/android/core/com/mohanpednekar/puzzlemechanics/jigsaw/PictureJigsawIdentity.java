package com.mohanpednekar.puzzlemechanics.jigsaw;

import java.util.Objects;

/**
 * Immutable identity for a picture-jigsaw practice puzzle. Seeds are preserved
 * as canonical unsigned 64-bit decimal strings and never converted through
 * signed {@code long} or floating-point values.
 */
public final class PictureJigsawIdentity {
    public static final int SUPPORTED_RECIPE_VERSION = 1;
    private static final String UINT64_MAX = "18446744073709551615";

    private final int recipeVersion;
    private final String difficulty;
    private final String seed;

    public PictureJigsawIdentity(int recipeVersion, String difficulty, String seed) {
        if (recipeVersion <= 0) {
            throw new IllegalArgumentException("recipeVersion must be positive: " + recipeVersion);
        }
        if (difficulty == null || difficulty.isEmpty()) {
            throw new IllegalArgumentException("difficulty must be non-empty");
        }
        if (!isCanonicalUInt64(seed)) {
            throw new IllegalArgumentException("seed must be a canonical UInt64 decimal string: " + seed);
        }
        this.recipeVersion = recipeVersion;
        this.difficulty = difficulty;
        this.seed = seed;
    }

    public static boolean isCanonicalUInt64(String text) {
        if (text == null || text.isEmpty() || text.length() > UINT64_MAX.length()) {
            return false;
        }
        if (text.length() > 1 && text.charAt(0) == '0') {
            return false;
        }
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            if (c < '0' || c > '9') {
                return false;
            }
        }
        if (text.length() == UINT64_MAX.length() && text.compareTo(UINT64_MAX) > 0) {
            return false;
        }
        return true;
    }

    public int getRecipeVersion() {
        return recipeVersion;
    }

    public String getDifficulty() {
        return difficulty;
    }

    public String getSeed() {
        return seed;
    }

    @Override
    public boolean equals(Object o) {
        if (this == o) return true;
        if (!(o instanceof PictureJigsawIdentity)) return false;
        PictureJigsawIdentity that = (PictureJigsawIdentity) o;
        return recipeVersion == that.recipeVersion
                && difficulty.equals(that.difficulty)
                && seed.equals(that.seed);
    }

    @Override
    public int hashCode() {
        return Objects.hash(recipeVersion, difficulty, seed);
    }

    @Override
    public String toString() {
        return "PictureJigsawIdentity{recipeVersion=" + recipeVersion
                + ", difficulty='" + difficulty + "', seed='" + seed + "'}";
    }
}
