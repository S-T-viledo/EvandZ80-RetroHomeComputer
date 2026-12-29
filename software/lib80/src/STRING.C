/* lib80 string/memory primitives (C80 dialect: explicit loops, 16-bit int). */

char *memcpy(char *destination, char *source, unsigned int count)
{
    char *result = destination;
    unsigned int i = 0;
    while (i < count) {
        destination[i] = source[i];
        i = i + 1;
    }
    return result;
}

char *memmove(char *destination, char *source, unsigned int count)
{
    char *result = destination;
    unsigned int i;
    unsigned int d = (unsigned int)destination;
    unsigned int s = (unsigned int)source;
    if (d <= s) {
        i = 0;
        while (i < count) {
            destination[i] = source[i];
            i = i + 1;
        }
    } else {
        i = count;
        while (i != 0) {
            i = i - 1;
            destination[i] = source[i];
        }
    }
    return result;
}

char *memset(char *destination, int value, unsigned int count)
{
    char *result = destination;
    unsigned int i = 0;
    while (i < count) {
        destination[i] = value;
        i = i + 1;
    }
    return result;
}

unsigned int strlen(char *text)
{
    unsigned int length = 0;
    while (text[length] != 0) {
        length = length + 1;
    }
    return length;
}

char *strcpy(char *destination, char *source)
{
    char *result = destination;
    unsigned int i = 0;
    while (source[i] != 0) {
        destination[i] = source[i];
        i = i + 1;
    }
    destination[i] = 0;
    return result;
}

char *strncpy(char *destination, char *source, unsigned int count)
{
    char *result = destination;
    unsigned int i = 0;
    while (i < count) {
        if (source[i] == 0) {
            destination[i] = 0;
        } else {
            destination[i] = source[i];
        }
        i = i + 1;
    }
    return result;
}

char *strcat(char *destination, char *source)
{
    char *result = destination;
    unsigned int i = strlen(destination);
    unsigned int j = 0;
    while (source[j] != 0) {
        destination[i] = source[j];
        i = i + 1;
        j = j + 1;
    }
    destination[i] = 0;
    return result;
}

int strcmp(char *left, char *right)
{
    unsigned int i = 0;
    while (left[i] == right[i]) {
        if (left[i] == 0) {
            return 0;
        }
        i = i + 1;
    }
    return left[i] - right[i];
}

int memcmp(char *left, char *right, unsigned int count)
{
    unsigned int i = 0;
    while (i < count) {
        if (left[i] != right[i]) {
            return left[i] - right[i];
        }
        i = i + 1;
    }
    return 0;
}
