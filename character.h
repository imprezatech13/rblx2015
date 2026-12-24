#import <SceneKit/SceneKit.h>
/* wear[]: shirt, pants, face, skin, hat, back, animation */
UIColor *Hex(int rgb);
UIImage *FaceImage(int face, UIColor *skin);
SCNNode *MakeCharacter(void);
void DressCharacter(SCNNode *node, const int *wear);
void PoseCharacter(SCNNode *node, int anim, float time);
void LoadWear(int *wear);
void SaveWear(const int *wear);
extern const int kShirts[8], kSkins[8];
