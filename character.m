#import "character.h"
#import "meshes.h"

const int kShirts[8] = {0x0D69AC, 0xC4281C, 0x1B1B1B, 0xF2F2F2, 0x4B974B, 0x8E44AD, 0xE8862A, 0xF48FB1};
const int kSkins[8] = {0xF5CD30, 0xF7D6B5, 0xE0AC7E, 0xC68642, 0x8D5524, 0x5C3A21, 0xA3A2A5, 0x75C46B};
UIColor *Hex(int c) {
    return [UIColor colorWithRed:((c >> 16) & 255) / 255.0 green:((c >> 8) & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1];
}

/* One body part of character.glb. */
static SCNGeometry *Part(int p, BOOL skeleton) {
    int count = skeleton ? kSVerts[p] : kVerts[p];
    int indices = skeleton ? kSCount[p] : kCount[p];
    const float *vp = skeleton ? kSPos[p] : kPos[p];
    const float *vn = skeleton ? kSNor[p] : kNor[p];
    const float *vt = skeleton ? kSTex[p] : kTex[p];
    const unsigned short *vi = skeleton ? kSIdx[p] : kIdx[p];
    SCNVector3 *pos = malloc(count * sizeof(SCNVector3));
    SCNVector3 *nor = malloc(count * sizeof(SCNVector3));
    for (int i = 0; i < count; i++) {
        pos[i] = SCNVector3Make(vp[i*3], vp[i*3+1], vp[i*3+2]);
        nor[i] = SCNVector3Make(vn[i*3], vn[i*3+1], vn[i*3+2]);
    }
    NSData *data = [NSData dataWithBytes:vi length:indices * sizeof(unsigned short)];
    SCNGeometry *g = [SCNGeometry geometryWithSources:[NSArray arrayWithObjects:
            [SCNGeometrySource geometrySourceWithVertices:pos count:count],
            [SCNGeometrySource geometrySourceWithNormals:nor count:count],
            /* 32-bit floats: CGPoint is 64-bit, which iOS 9 SceneKit cannot draw */
            [SCNGeometrySource geometrySourceWithData:[NSData dataWithBytes:vt length:count * 2 * sizeof(float)]
                semantic:SCNGeometrySourceSemanticTexcoord vectorCount:count floatComponents:YES
                componentsPerVector:2 bytesPerComponent:sizeof(float) dataOffset:0 dataStride:2 * sizeof(float)], nil]
        elements:[NSArray arrayWithObject:[SCNGeometryElement geometryElementWithData:data
            primitiveType:SCNGeometryPrimitiveTypeTriangles primitiveCount:indices / 3 bytesPerIndex:2]]];
    free(pos);
    free(nor);
    return g;
}

static void Paint(SCNGeometry *g, id contents) {
    SCNMaterial *m = [SCNMaterial material];
    m.diffuse.contents = contents;
    m.doubleSided = YES;
    g.materials = [NSArray arrayWithObject:m];
}

/* children 0-5 are body parts, 6 is the hat, 7 the back item (both follow a part) */
SCNNode *MakeCharacter(void) {
    SCNNode *node = [SCNNode node];
    for (int i = 0; i < 6; i++) [node addChildNode:[SCNNode nodeWithGeometry:Part(i, NO)]];
    [node addChildNode:[SCNNode node]];
    [node addChildNode:[SCNNode node]];
    return node;
}

/* wear[2] is the character: 0 is plain grey, 1 is the skeleton */
void DressCharacter(SCNNode *node, const int *wear) {
    BOOL skeleton = wear[2] == 1;
    for (int i = 0; i < 6; i++) {
        SCNGeometry *g = Part(i, skeleton);
        Paint(g, skeleton ? (id)[UIImage imageNamed:@"ic-skeleton.png"] : (id)Hex(0xA3A2A5));
        g.firstMaterial.diffuse.wrapS = SCNWrapModeRepeat;
        g.firstMaterial.diffuse.wrapT = SCNWrapModeRepeat;
        [(SCNNode *)[node.childNodes objectAtIndex:i] setGeometry:g];
    }
}

void PoseCharacter(SCNNode *node, int anim, float time) {
    const float *frames[8] = { kIdle, kRun, kJump, kFall, kWalk, kClimb, kSit, kDance };
    const int lengths[8] = { kIdleFrames, kRunFrames, kJumpFrames, kFallFrames, kWalkFrames, kClimbFrames, kSitFrames, kDanceFrames };
    /* blend between the two nearest frames so it stays smooth at 60 frames a second */
    int count = lengths[anim] - 1;
    float at = time * 30;
    at = anim == 2 || anim == 6 ? MIN(at, count) : fmodf(at, count);
    int frame = (int)at;
    float part = at - frame;
    NSArray *body = node.childNodes;
    SCNMatrix4 m[6], after[6];
    memcpy(m, frames[anim] + frame * 96, sizeof(m));
    memcpy(after, frames[anim] + MIN(frame + 1, count) * 96, sizeof(after));
    float *a = (float *)m, *b = (float *)after;
    for (int n = 0; n < 96; n++) a[n] += (b[n] - a[n]) * part;
    for (int i = 0; i < 6; i++) [(SCNNode *)[body objectAtIndex:i] setTransform:m[i]];
    /* hat follows the head, back item follows the torso */
    for (int h = 0; h < 2; h++) {
        int part = h == 0 ? 1 : 0;
        SCNMatrix4 rest;
        memcpy(&rest, kIdle + part * 16, sizeof(rest));
        SCNNode *holder = [body objectAtIndex:6 + h];
        holder.transform = SCNMatrix4Mult(SCNMatrix4Invert(rest), m[part]);
    }
}

static NSString *Key(void) {
    NSString *who = [[NSUserDefaults standardUserDefaults] stringForKey:@"current"];
    return [@"wear-" stringByAppendingString:who ? [who lowercaseString] : @""];
}
void LoadWear(int *wear) {
    NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:Key()];
    for (int i = 0; i < 7; i++) wear[i] = i < (int)saved.count ? [[saved objectAtIndex:i] intValue] : 0;
}
void SaveWear(const int *wear) {
    NSMutableArray *a = [NSMutableArray array];
    for (int i = 0; i < 7; i++) [a addObject:[NSNumber numberWithInt:wear[i]]];
    [[NSUserDefaults standardUserDefaults] setObject:a forKey:Key()];
}
