#include "rmodels.c"

Model read_model(const char *fileName)
{
    return IsFileExtension(fileName, ".obj") ? LoadOBJ(fileName) : LoadGLTF(fileName);
}
