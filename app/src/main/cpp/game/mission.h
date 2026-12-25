#pragma once
#include <map>
#include <string>
#include <vector>
#include "../core/math.h"

struct Prop { std::string model; Vec3 pos; float yaw, scale = 1; Vec3 tint{1, 1, 1}; };
struct Node { int id; Vec3 pos; float yaw; std::vector<int> links; };        // player cover
struct Cover { int id; Vec3 pos; bool low; float side; };                    // enemy cover; side = step-out distance
struct Lamp { Vec3 pos; float radius; Vec3 color; };
struct Role { std::string model, pose; };                                    // pose: stand, lying, kneel
enum class Cmd { Say, Wait, Objective, Enemy, WaitClear, WaitTargets, Target, Travel, Checkpoint, Duel, Choice, Music, End, Toast, Give,
                 Use, Goto, Hide, Show, Blast, Fall, Countdown, Disarm, Card, Remember, Remove, Honor, Speed };
struct Step { Cmd cmd; std::vector<std::string> args; int line; std::string cond; };

struct Mission {
    std::string title, env = "dusk", weather, ambience = "wind";
    std::vector<std::string> scene{"ground", "hills", "brush0", "brush1", "brush2", "brush3", "brush4", "brush5", "brush6", "brush7"};
    std::vector<Prop> props, passing;    // passing: scenery that slides by (train)
    float scroll = 0, period = 1;        // speed in m/s, length of the repeated landscape
    float floor = 0;                     // height of the lowest ground: bullets and falling bodies stop there
    std::vector<Node> nodes;
    std::vector<Cover> covers;
    std::vector<Lamp> lamps;
    std::vector<Vec3> powder;            // optional explosive barrels
    std::map<std::string, Role> cast;
    std::vector<Step> steps;
    int startNode = 0;
    const Node* node(int id) const;
    const Cover* cover(int id) const;
    int next(int from, int to) const;    // first cover on the shortest way, or `to` when there is none
    // Returns an empty string or a message naming the faulty line.
    static std::string parse(const std::string& text, Mission& out);
};

// Boxes that stop bullets, in model space.
struct Box { Vec3 centre, half; char material; float yaw = 0; };  // 'w' wood, 's' stone, 'm' metal, 'd' dirt
using Colliders = std::map<std::string, std::vector<Box>>;
Colliders parseColliders(const std::string& text);
