#pragma once
#include <map>
#include <string>
#include <vector>
#include "../core/math.h"

struct Prop { std::string model; Vec3 pos; float yaw; };
struct Node { int id; Vec3 pos; float yaw; std::vector<int> links; };        // player cover
struct Cover { int id; Vec3 pos; bool low; float side; };                    // enemy cover; side = step-out distance
enum class Cmd { Say, Wait, Objective, Enemy, WaitClear, WaitTargets, Target, Travel, Checkpoint, Duel, Choice, Music, End, Toast, Give };
struct Step { Cmd cmd; std::vector<std::string> args; int line; };

struct Mission {
    std::string title, env = "dusk";
    std::vector<Prop> props;
    std::vector<Node> nodes;
    std::vector<Cover> covers;
    std::vector<Step> steps;
    int startNode = 0;
    const Node* node(int id) const;
    const Cover* cover(int id) const;
    // Returns an empty string or a message naming the faulty line.
    static std::string parse(const std::string& text, Mission& out);
};

// Boxes that stop bullets, in model space.
struct Box { Vec3 centre, half; char material; };  // 'w' wood, 's' stone, 'm' metal
using Colliders = std::map<std::string, std::vector<Box>>;
Colliders parseColliders(const std::string& text);
