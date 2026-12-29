"""Small directory-only FAT32 fixture. Root chain 2 -> 6, child cluster 4."""
from struct import pack_into


def test_card():
    image = bytearray(512*128)
    image[510:512] = image[1022:1024] = b'\x55\xaa'
    image[450] = 12
    pack_into('<II', image, 454, 1, 127)
    pack_into('<HBHB', image, 512+11, 512, 1, 1, 1)
    pack_into('<IIII', image, 512+32, 127, 1, 0, 2)
    pack_into('<7I', image, 1024, 0xffffff8, 0xfffffff, 6, 0xfffffff,
              0xfffffff, 0xfffffff, 0xfffffff)

    def item(sector, slot, name, size, cluster=0):
        p = sector*512+32*slot
        assert len(name) == 11
        image[p:p+11] = name.encode()
        image[p+11] = 16 if cluster else 32
        pack_into('<HI', image, p+26, cluster, size)

    for i in range(16):
        image[1536+i*32] = 229
    item(3, 0, 'PICTURES   ', 0, 4)
    item(3, 1, 'HZK16   FNT', 282752)
    item(3, 2, 'MOVIE   AV ', 167116800)
    item(3, 3, 'MUSIC   PCM', 8388608)
    item(3, 4, 'PHOTO   565', 614400)
    item(3, 5, 'PHOTO   RGB', 307200)
    item(7, 0, 'README  TXT', 1027)
    item(5, 0, 'SUNSET  RGB', 307200)
    item(5, 1, 'FOREST  565', 614400)
    return image


class LargeCard:
    """Sparse MBR image with eight-sector clusters and a high child cluster."""
    def __init__(self):
        src = test_card()
        mbr, boot = src[:512], src[512:1024]
        pack_into('<II', mbr, 454, 2048, 800000)
        pack_into('<HBHB', boot, 11, 512, 8, 32, 2)
        pack_into('<II', boot, 32, 800000, 1024)
        start = 2048+32+2048
        directory = src[1536:2048]
        pack_into('<H', directory, 20, 1)
        deleted = bytes([229])+bytes(31)
        self.blocks = {0:mbr, 2048:boot, 2080:src[1024:1536], start:directory,
                       start+32:src[3584:4096], start+65538*8:src[2560:3072]}
        for i in range(1,8):
            self.blocks[start+i] = deleted*16

    def __len__(self):
        return (2048+800000)*512

    def __getitem__(self, section):
        return self.blocks.get(section.start//512, bytes(512))
