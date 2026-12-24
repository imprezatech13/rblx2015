#import "character.h"
#import "meshes.h"

const int kShirts[8] = {0x0D69AC, 0xC4281C, 0x1B1B1B, 0xF2F2F2, 0x4B974B, 0x8E44AD, 0xE8862A, 0xF48FB1};
const int kSkins[8] = {0xF5CD30, 0xF7D6B5, 0xE0AC7E, 0xC68642, 0x8D5524, 0x5C3A21, 0xA3A2A5, 0x75C46B};
UIColor *Hex(int c) {
    return [UIColor colorWithRed:((c >> 16) & 255) / 255.0 green:((c >> 8) & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1];
}

/* The head's part of the texture is upside down, centred near (951, 448). */
UIImage *FaceImage(int face, UIColor *skin) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(1024, 512), YES, 1);
    [skin setFill];
    UIRectFill(CGRectMake(0, 0, 1024, 512));
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextTranslateCTM(c, 951, 448);
    CGContextRotateCTM(c, M_PI);
    [[UIColor blackColor] set];
    if (face == 4) { /* shades */
        UIRectFill(CGRectMake(-32, -22, 28, 16));
        UIRectFill(CGRectMake(4, -22, 28, 16));
        UIRectFill(CGRectMake(-6, -20, 12, 4));
    } else {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(-22, -26, 9, 20)] fill];
        if (face == 2) UIRectFill(CGRectMake(11, -16, 14, 4)); /* wink */
        else [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(13, -26, 9, 20)] fill];
    }
    UIBezierPath *m = [UIBezierPath bezierPath];
    if (face == 3) m = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(-9, 8, 18, 20)];
    else if (face == 5) { [m moveToPoint:CGPointMake(-20, 18)]; [m addLineToPoint:CGPointMake(20, 18)]; }
    else [m addArcWithCenter:CGPointMake(0, 2) radius:24 startAngle:0.5 endAngle:M_PI - 0.5 clockwise:YES];
    if (face == 1) { [m closePath]; [m fill]; }
    m.lineWidth = 5;
    [m stroke];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

/* One body part of character.glb. */
static SCNGeometry *Part(int p) {
    int count = kVerts[p];
    SCNVector3 *pos = malloc(count * sizeof(SCNVector3));
    SCNVector3 *nor = malloc(count * sizeof(SCNVector3));
    for (int i = 0; i < count; i++) {
        pos[i] = SCNVector3Make(kPos[p][i*3], kPos[p][i*3+1], kPos[p][i*3+2]);
        nor[i] = SCNVector3Make(kNor[p][i*3], kNor[p][i*3+1], kNor[p][i*3+2]);
    }
    NSData *data = [NSData dataWithBytes:kIdx[p] length:kCount[p] * sizeof(unsigned short)];
    SCNGeometry *g = [SCNGeometry geometryWithSources:[NSArray arrayWithObjects:
            [SCNGeometrySource geometrySourceWithVertices:pos count:count],
            [SCNGeometrySource geometrySourceWithNormals:nor count:count],
            /* 32-bit floats: CGPoint is 64-bit, which iOS 9 SceneKit cannot draw */
            [SCNGeometrySource geometrySourceWithData:[NSData dataWithBytes:kTex[p] length:count * 2 * sizeof(float)]
                semantic:SCNGeometrySourceSemanticTexcoord vectorCount:count floatComponents:YES
                componentsPerVector:2 bytesPerComponent:sizeof(float) dataOffset:0 dataStride:2 * sizeof(float)], nil]
        elements:[NSArray arrayWithObject:[SCNGeometryElement geometryElementWithData:data
            primitiveType:SCNGeometryPrimitiveTypeTriangles primitiveCount:kCount[p] / 3 bytesPerIndex:2]]];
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

static SCNNode *Piece(SCNNode *to, SCNGeometry *g, int color, float x, float y, float z) {
    SCNNode *n = [SCNNode nodeWithGeometry:g];
    Paint(g, Hex(color));
    n.position = SCNVector3Make(x, y, z);
    [to addChildNode:n];
    return n;
}

/* children 0-5 are body parts, 6 is the hat, 7 the back item (both follow a part) */
SCNNode *MakeCharacter(void) {
    SCNNode *node = [SCNNode node];
    for (int i = 0; i < 6; i++) [node addChildNode:[SCNNode nodeWithGeometry:Part(i)]];
    [node addChildNode:[SCNNode node]];
    [node addChildNode:[SCNNode node]];
    return node;
}

void DressCharacter(SCNNode *node, const int *wear) {
    UIColor *skin = Hex(kSkins[wear[3]]);
    int colors[2] = { kShirts[wear[0]], wear[1] ? kShirts[wear[1] - 1] : 0xA4BD47 };
    NSArray *body = node.childNodes;
    for (int i = 0; i < 6; i++) {
        id paint = i == 0 ? Hex(colors[0]) : i == 1 ? (id)FaceImage(wear[2], skin) : i < 4 ? skin : Hex(colors[1]);
        Paint([(SCNNode *)[body objectAtIndex:i] geometry], paint);
    }
    /* Items are placed in studs; "base" undoes the head's and torso's rest position. */
    SCNNode *holders[2] = { [body objectAtIndex:6], [body objectAtIndex:7] };
    for (int h = 0; h < 2; h++)
        for (SCNNode *old in [NSArray arrayWithArray:holders[h].childNodes]) [old removeFromParentNode];
    SCNNode *hat = [SCNNode node];
    [holders[0] addChildNode:hat];
    int k = wear[4];
    if (k == 1 || k == 2) {
        int c = k == 1 ? 0xC4281C : 0x0D69AC;
        Piece(hat, [SCNCylinder cylinderWithRadius:0.68 height:0.4], c, 0, 5.3, 0);
        Piece(hat, [SCNBox boxWithWidth:0.9 height:0.1 length:0.7 chamferRadius:0.05], c, 0, 5.15, -0.8);
    } else if (k == 3) {
        Piece(hat, [SCNCylinder cylinderWithRadius:0.95 height:0.1], 0x1B1B1B, 0, 5.2, 0);
        Piece(hat, [SCNCylinder cylinderWithRadius:0.6 height:1.0], 0x1B1B1B, 0, 5.7, 0);
    } else if (k == 4) {
        Piece(hat, [SCNTube tubeWithInnerRadius:0.55 outerRadius:0.68 height:0.35], 0xF5C518, 0, 5.3, 0);
        for (int i = 0; i < 6; i++)
            Piece(hat, [SCNCone coneWithTopRadius:0 bottomRadius:0.16 height:0.4], 0xF5C518,
                  0.6f * cosf(i * 1.047f), 5.65, 0.6f * sinf(i * 1.047f));
    } else if (k == 5) {
        Piece(hat, [SCNTorus torusWithRingRadius:0.6 pipeRadius:0.08], 0xFFE766, 0, 5.75, 0);
    } else if (k == 6) {
        for (int s = -1; s <= 1; s += 2)
            Piece(hat, [SCNCone coneWithTopRadius:0 bottomRadius:0.22 height:0.7], 0xB3261E, s * 0.5f, 5.4, 0)
                .eulerAngles = SCNVector3Make(0, 0, -s * 0.5f);
    }
    if (wear[5]) {
        for (int s = -1; s <= 1; s += 2)
            for (int i = 0; i < 3; i++)
                Piece(holders[1], [SCNBox boxWithWidth:2.2 - i * 0.4 height:0.45 length:0.12 chamferRadius:0.06],
                      0xF4F4F8, s * (1.3f - i * 0.15f), 3.7 - i * 0.45f, 0.7).eulerAngles = SCNVector3Make(0, 0, s * (0.5f - i * 0.2f));
    }
}

void PoseCharacter(SCNNode *node, int anim, float time) {
    const float *frames[8] = { kIdle, kRun, kJump, kFall, kWalk, kClimb, kSit, kDance };
    const int lengths[8] = { kIdleFrames, kRunFrames, kJumpFrames, kFallFrames, kWalkFrames, kClimbFrames, kSitFrames, kDanceFrames };
    int frame = (int)(time * 30);
    frame = anim == 2 || anim == 6 ? MIN(frame, lengths[anim] - 1) : frame % (lengths[anim] - 1);
    NSArray *body = node.childNodes;
    SCNMatrix4 m[6];
    memcpy(m, frames[anim] + frame * 96, sizeof(m));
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
