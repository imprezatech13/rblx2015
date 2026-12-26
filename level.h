#import "stages.h"
/* The Escape McDonalds Obby map, converted from the .rbxlx (binary data, named .png only so the build copies it). 29 floats per part:
   0 position, 3 rotation, 12 size, 15 rgba, 19 solid, 20 shape, 21 kind, 22 stage, 23 teleport target, 26 mesh size */
enum { PART = 29, KILL = 1, KILLSPIN = 2, SPIN = 3, TELEPORT = 4, SPAWN = 5 };

static NSData *LoadLevel(SCNScene *scene, NSMutableArray *nodes) {
    NSData *data = [NSData dataWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"ic-level" ofType:@"png"]];
    const float *f = data.bytes;
    NSMutableDictionary *shared = [NSMutableDictionary dictionary]; /* identical parts share a shape */
    for (int i = 0; i < (int)(data.length / (PART * 4)); i++, f += PART) {
        float x = f[26], y = f[27], z = f[28];
        int shape = (int)f[20];
        NSString *key = [NSString stringWithFormat:@"%d %f %f %f %f %f %f %f", shape, x, y, z, f[15], f[16], f[17], f[18]];
        SCNGeometry *g = [shared objectForKey:key];
        if (!g) {
            if (shape == 1 || shape == 6) g = [SCNSphere sphereWithRadius:0.5];
            else if (shape == 2 || shape == 5) g = [SCNCylinder cylinderWithRadius:0.5 height:1];
            else if (shape == 3) {
                UIBezierPath *slope = [UIBezierPath bezierPath];
                [slope moveToPoint:CGPointMake(-z / 2, -y / 2)];
                [slope addLineToPoint:CGPointMake(z / 2, -y / 2)];
                [slope addLineToPoint:CGPointMake(-z / 2, y / 2)];
                [slope closePath];
                g = [SCNShape shapeWithPath:slope extrusionDepth:x];
            } else g = [SCNBox boxWithWidth:x height:y length:z chamferRadius:0];
            SCNMaterial *m = [SCNMaterial material];
            m.diffuse.contents = [UIColor colorWithRed:f[15] green:f[16] blue:f[17] alpha:1];
            m.transparency = f[18];
            g.materials = [NSArray arrayWithObject:m];
            [shared setObject:g forKey:key];
        }
        SCNNode *shapeNode = [SCNNode nodeWithGeometry:g];
        if (shape == 1 || shape == 6) shapeNode.scale = SCNVector3Make(x, y, z);
        if (shape == 5) shapeNode.scale = SCNVector3Make(x, y, z);
        if (shape == 2) { /* Roblox cylinders lie along X */
            shapeNode.eulerAngles = SCNVector3Make(0, 0, M_PI_2);
            shapeNode.scale = SCNVector3Make(y, x, z);
        }
        if (shape == 3) shapeNode.eulerAngles = SCNVector3Make(0, M_PI_2, 0);
        SCNNode *node = [SCNNode node];
        SCNMatrix4 m = { f[3], f[6], f[9], 0,  f[4], f[7], f[10], 0,  f[5], f[8], f[11], 0,  f[0], f[1], f[2], 1 };
        node.transform = m;
        node.hidden = f[18] < 0.02f;
        [node addChildNode:shapeNode];
        [scene.rootNode addChildNode:node];
        [nodes addObject:node];
    }
    return data;
}

/* Pushes a ball of radius r out of a part. c is its centre; out receives the push. */
static BOOL Push(const float *f, const float *R, const float *c, float r, float *out) {
    float d[3] = { c[0] - f[0], c[1] - f[1], c[2] - f[2] };
    float reach = r + (fabsf(f[12]) + fabsf(f[13]) + fabsf(f[14])) / 2;
    if (d[0] * d[0] + d[1] * d[1] + d[2] * d[2] > reach * reach) return NO;
    float l[3], n[3] = {0, 0, 0}, depth;
    for (int i = 0; i < 3; i++) l[i] = R[i] * d[0] + R[3 + i] * d[1] + R[6 + i] * d[2];
    if ((int)f[20] == 1) {
        float len = sqrtf(l[0] * l[0] + l[1] * l[1] + l[2] * l[2]);
        depth = r + f[12] / 2 - len;
        for (int i = 0; i < 3; i++) n[i] = l[i] / (len + 0.0001f);
    } else {
        float q[3], e[3], len = 0;
        for (int i = 0; i < 3; i++) q[i] = MAX(-f[12 + i] / 2, MIN(f[12 + i] / 2, l[i]));
        float sy = f[13], sz = f[14], norm = sqrtf(sy * sy + sz * sz);
        float ny = sz / norm, nz = -sy / norm; /* a wedge's sloped face */
        float above = l[1] * ny + l[2] * nz;
        if ((int)f[20] == 3 && q[1] * ny + q[2] * nz > 0) {
            float over = q[1] * ny + q[2] * nz;
            q[1] -= over * ny;
            q[2] -= over * nz;
        }
        for (int i = 0; i < 3; i++) { e[i] = l[i] - q[i]; len += e[i] * e[i]; }
        len = sqrtf(len);
        if (len > 0.0001f) {
            depth = r - len;
            for (int i = 0; i < 3; i++) n[i] = e[i] / len;
        } else { /* centre is inside: leave by the nearest face */
            int axis = 0;
            float best = 1e9f;
            for (int i = 0; i < 3; i++) {
                float gap = f[12 + i] / 2 - fabsf(l[i]);
                if (gap < best) { best = gap; axis = i; }
            }
            n[axis] = l[axis] < 0 ? -1 : 1;
            depth = best + r;
            if ((int)f[20] == 3 && -above < best) { n[0] = 0; n[1] = ny; n[2] = nz; depth = r - above; }
        }
    }
    if (depth <= 0) return NO;
    for (int i = 0; i < 3; i++) out[i] = (R[i * 3] * n[0] + R[i * 3 + 1] * n[1] + R[i * 3 + 2] * n[2]) * depth;
    return YES;
}
