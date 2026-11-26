using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using UnityEditor;
using UnityEditor.U2D.Sprites;
using UnityEngine;

// Corta automáticamente los spritesheets que exporta la app SheetForge.
//
// La app guarda un PNG normal con un bloque de datos propio (chunk "sfMd") que lleva en JSON:
// los rectángulos de cada frame, su pivote, PPU, filtro y compresión. Al importar el PNG:
//   - Sprite Mode = Multiple, un sprite por frame: <nombre>_0, <nombre>_1, ...
//   - Pivote custom por frame (la app ya lo calcula teniendo en cuenta el recorte)
//   - Los IDs de los sprites se mantienen por nombre: volver a exportar no rompe referencias
// Si el PNG no tiene el bloque (cualquier otra textura) no se toca nada.
// Si el bloque no cambió desde la última importación tampoco se toca, así se respetan
// los cambios hechos a mano en el Inspector.
//
// Lo instala la app (botón "Instalar importador") junto a SheetForge.Editor.asmdef, que solo compila
// este archivo si el proyecto tiene el paquete 2D Sprite (com.unity.2d.sprite).
namespace SheetForge.EditorTools
{
public class SheetForgeImporter : AssetPostprocessor
{
    // La app compara este número para ofrecer "Actualizar importador"
    public const int Version = 1;

    private const string ChunkType = "sfMd";
    private const string UserDataPrefix = "SheetForge:";

    [Serializable]
    private class SheetFrame
    {
        public string name;
        public int x, y, w, h;   // en píxeles, origen abajo a la izquierda (como Unity)
        public float px, py;     // pivote normalizado dentro del rect
    }

    [Serializable]
    private class SheetData
    {
        public int version;
        public string name;
        public int width, height;
        public float ppu = 100f;
        public string filter = "bilinear";     // point | bilinear | trilinear
        public string compression = "normal";  // none | low | normal | high
        public SheetFrame[] frames;
    }

    public override uint GetVersion() => 1;

    private void OnPreprocessTexture()
    {
        if (!assetPath.EndsWith(".png", StringComparison.OrdinalIgnoreCase))
            return;

        string json = ReadSheetChunk(assetPath);

        if (json == null)
            return;

        var importer = (TextureImporter)assetImporter;
        string marker = UserDataPrefix + Hash128.Compute(json);

        // Mismo bloque que la última vez: ya está cortado (y quizá retocado a mano)
        if (importer.userData == marker && importer.spriteImportMode == SpriteImportMode.Multiple)
            return;

        SheetData sheet;

        try
        {
            sheet = JsonUtility.FromJson<SheetData>(json);
        }
        catch (Exception e)
        {
            Debug.LogError($"[SheetForge] Datos inválidos en {assetPath}: {e.Message}");
            return;
        }

        if (sheet?.frames == null || sheet.frames.Length == 0)
            return;

        ApplyTextureSettings(importer, sheet);

        if (!ApplySpriteRects(importer, sheet))
            return;

        importer.userData = marker;
        Debug.Log($"[SheetForge] {assetPath}: {sheet.frames.Length} sprites ({sheet.width}x{sheet.height})");
    }

    private static void ApplyTextureSettings(TextureImporter importer, SheetData sheet)
    {
        importer.textureType = TextureImporterType.Sprite;
        importer.spriteImportMode = SpriteImportMode.Multiple;
        importer.spritePixelsPerUnit = sheet.ppu > 0f ? sheet.ppu : 100f;
        importer.mipmapEnabled = false;
        importer.alphaIsTransparency = true;
        importer.wrapMode = TextureWrapMode.Clamp;

        importer.filterMode = sheet.filter switch
        {
            "point" => FilterMode.Point,
            "trilinear" => FilterMode.Trilinear,
            _ => FilterMode.Bilinear,
        };

        importer.textureCompression = sheet.compression switch
        {
            "none" => TextureImporterCompression.Uncompressed,
            "low" => TextureImporterCompression.CompressedLQ,
            "high" => TextureImporterCompression.CompressedHQ,
            _ => TextureImporterCompression.Compressed,
        };

        // Que Unity no encoja la textura: el tamaño máximo tiene que cubrir el sheet entero
        int needed = Mathf.Min(16384, Mathf.NextPowerOfTwo(Mathf.Max(sheet.width, sheet.height)));

        if (importer.maxTextureSize < needed)
            importer.maxTextureSize = needed;
    }

    private bool ApplySpriteRects(TextureImporter importer, SheetData sheet)
    {
        var factory = new SpriteDataProviderFactories();
        factory.Init();
        ISpriteEditorDataProvider dataProvider = factory.GetSpriteEditorDataProviderFromObject(importer);

        if (dataProvider == null)
        {
            Debug.LogError($"[SheetForge] {assetPath}: el importador no admite editar sprites");
            return false;
        }

        dataProvider.InitSpriteEditorDataProvider();

        var editCapability = dataProvider.GetDataProvider<ISpriteFrameEditCapability>();

        if (editCapability != null)
        {
            EditCapability capability = editCapability.GetEditCapability();

            if (!capability.HasCapability(EEditCapability.CreateAndDeleteSprite) ||
                !capability.HasCapability(EEditCapability.EditSpriteRect) ||
                !capability.HasCapability(EEditCapability.EditPivot) ||
                !capability.HasCapability(EEditCapability.EditSpriteName))
            {
                Debug.LogError($"[SheetForge] {assetPath}: el importador no permite cortar sprites");
                return false;
            }
        }

        // IDs existentes por nombre: así las animaciones y prefabs siguen apuntando al mismo sprite
        var existingIds = new Dictionary<string, GUID>();

        foreach (SpriteRect existing in dataProvider.GetSpriteRects())
        {
            if (!string.IsNullOrEmpty(existing.name))
                existingIds[existing.name] = existing.spriteID;
        }

        var rects = new SpriteRect[sheet.frames.Length];

        for (int i = 0; i < sheet.frames.Length; i++)
        {
            SheetFrame frame = sheet.frames[i];
            string spriteName = string.IsNullOrEmpty(frame.name) ? $"{sheet.name}_{i}" : frame.name;

            rects[i] = new SpriteRect
            {
                name = spriteName,
                spriteID = existingIds.TryGetValue(spriteName, out GUID id) ? id : GUID.Generate(),
                rect = new Rect(frame.x, frame.y, frame.w, frame.h),
                alignment = SpriteAlignment.Custom,
                pivot = new Vector2(frame.px, frame.py),
                border = Vector4.zero,
            };
        }

        dataProvider.SetSpriteRects(rects);

        // Unity 2021.2+: la tabla nombre -> fileID es la que mantiene estables las referencias
        var nameFileIdProvider = dataProvider.GetDataProvider<ISpriteNameFileIdDataProvider>();

        if (nameFileIdProvider != null)
        {
            var pairs = new List<SpriteNameFileIdPair>(rects.Length);

            foreach (SpriteRect rect in rects)
                pairs.Add(new SpriteNameFileIdPair(rect.name, rect.spriteID));

            nameFileIdProvider.SetNameFileIdPairs(pairs);
        }

        dataProvider.Apply();
        return true;
    }

    // Busca el chunk "sfMd" sin leer el PNG entero: la app lo escribe justo después de IHDR
    private static string ReadSheetChunk(string path)
    {
        try
        {
            using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
            using var reader = new BinaryReader(stream);

            byte[] signature = reader.ReadBytes(8);

            if (signature.Length < 8 || signature[0] != 0x89 || signature[1] != (byte)'P')
                return null;

            while (stream.Position + 8 <= stream.Length)
            {
                byte[] lengthBytes = reader.ReadBytes(4);
                int length = (lengthBytes[0] << 24) | (lengthBytes[1] << 16) | (lengthBytes[2] << 8) | lengthBytes[3];
                string type = Encoding.ASCII.GetString(reader.ReadBytes(4));

                if (type == ChunkType)
                    return Encoding.UTF8.GetString(reader.ReadBytes(length));

                // Los datos de imagen empiezan: ya no va a aparecer
                if (type == "IDAT" || type == "IEND" || length < 0)
                    return null;

                stream.Seek(length + 4, SeekOrigin.Current); // datos + CRC
            }
        }
        catch (IOException)
        {
        }

        return null;
    }
}
}
