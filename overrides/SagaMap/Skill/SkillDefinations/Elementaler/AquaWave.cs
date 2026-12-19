namespace SagaMap.Skill.SkillDefinations.Elementaler
{
    using SagaDB.Actor;
    using SagaLib;
    using SagaMap.ActorEventHandlers;
    using SagaMap.Manager;
    using SagaMap.Mob;
    using SagaMap.Skill.Additions.Global;
    using System;
    using System.Collections.Generic;

    /// <summary>
    /// Aqua Wave / Tsunami (skill 3301): one wave rolls 13 cells forward from the
    /// caster and carries the enemies it touches along with it.
    /// [local patch] Upstream spawned three wave actors (one per lane, all
    /// starting on the same cell), so the client drew two or three waves. Each
    /// wave also ended as soon as a second actor stood in its way (the caster
    /// counts as the first), so it vanished at the first monster instead of
    /// pushing it, and pushing a pet threw an InvalidCastException that the
    /// tick swallowed. Now: one wave down the centre lane that still hits the
    /// two side lanes, pushes every target one cell per tick in the wave's
    /// direction, and stops only at terrain it cannot cross.
    /// </summary>
    public class AquaWave : ISkill
    {
        /// <summary>
        /// Cells the wave travels in front of the caster.
        /// </summary>
        private const int Distance = 13;

        public int TryCast(ActorPC sActor, SagaDB.Actor.Actor dActor, SkillArg args)
        {
            return 0;
        }

        public void Proc(SagaDB.Actor.Actor sActor, SagaDB.Actor.Actor dActor, SkillArg args, byte level)
        {
            ushort[] speeds = new ushort[4] { 400, 500, 600, 700 };
            Map map = Singleton<MapManager>.Instance.GetMap(sActor.MapID);
            int fx, fy;
            switch (Singleton<SkillHandler>.Instance.GetDirection(sActor))
            {
                case SkillHandler.ActorDirection.SouthWest: fx = -1; fy = 1; break;
                case SkillHandler.ActorDirection.West: fx = -1; fy = 0; break;
                case SkillHandler.ActorDirection.NorthWest: fx = -1; fy = -1; break;
                case SkillHandler.ActorDirection.North: fx = 0; fy = -1; break;
                case SkillHandler.ActorDirection.NorthEast: fx = 1; fy = -1; break;
                case SkillHandler.ActorDirection.East: fx = 1; fy = 0; break;
                case SkillHandler.ActorDirection.SouthEast: fx = 1; fy = 1; break;
                default: fx = 0; fy = 1; break; // South
            }
            int cx = SagaLib.Global.PosX16to8(sActor.X, map.Width);
            int cy = SagaLib.Global.PosY16to8(sActor.Y, map.Height);
            // like upstream's centre lane: start one cell behind the caster
            byte sx = Clamp(cx - fx, map.Width);
            byte sy = Clamp(cy - fy, map.Height);
            byte ex = Clamp(sx + fx * Distance, map.Width);
            byte ey = Clamp(sy + fy * Distance, map.Height);

            ActorSkill actor = new ActorSkill(args.skill, sActor);
            actor.MapID = sActor.MapID;
            actor.X = SagaLib.Global.PosX8to16(sx, map.Width);
            actor.Y = SagaLib.Global.PosY8to16(sy, map.Height);
            actor.Speed = speeds[Math.Min((int)level, speeds.Length - 1)];
            List<MapNode> path = new MobAI((SagaDB.Actor.Actor)actor, true).FindPath(sx, sy, ex, ey);
            if (path.Count == 0)
                path.Add(new MapNode() { x = sx, y = sy });
            // one extra cell at the end, so the targets on the last cell are pushed too
            int lx = path[path.Count - 1].x, ly = path[path.Count - 1].y;
            int dx = path.Count >= 2 ? lx - path[path.Count - 2].x : fx;
            int dy = path.Count >= 2 ? ly - path[path.Count - 2].y : fy;
            path.Add(new MapNode() { x = Clamp(lx + dx, map.Width), y = Clamp(ly + dy, map.Height) });

            actor.e = (ActorEventHandler)new NullEventHandler();
            map.RegisterActor((SagaDB.Actor.Actor)actor);
            actor.invisble = false;
            map.OnActorVisibilityChange((SagaDB.Actor.Actor)actor);
            new AquaWave.Activator(sActor, actor, args, path).Activate();
        }

        private static byte Clamp(int v, ushort size)
        {
            return (byte)Math.Max(0, Math.Min(v, Math.Min((int)size, 256) - 1));
        }

        private static bool Walkable(Map map, int x, int y)
        {
            return x >= 0 && y >= 0 && x < map.Width && y < map.Height && map.Info.walkable[x, y] == (byte)2;
        }

        private class Activator : MultiRunTask
        {
            private int count = 0;

            private float factor = 1f;

            private ActorSkill actor;

            private SagaDB.Actor.Actor caster;

            private SkillArg skill;

            private Map map;

            private List<MapNode> path;

            private Elements element;

            public Activator(SagaDB.Actor.Actor caster, ActorSkill actor, SkillArg args, List<MapNode> path)
            {
                this.actor = actor;
                this.caster = caster;
                this.skill = args.Clone();
                this.map = Singleton<MapManager>.Instance.GetMap(actor.MapID);
                this.period = 200;
                this.dueTime = 200;
                this.path = path;
                this.factor = this.CalcFactor(this.skill.skill.Level);
                this.element = Elements.Water;
            }

            private float CalcFactor(byte level)
            {
                float[] factors = new float[4] { 0.0f, 1.5f, 1.75f, 2f };
                return factors[Math.Min((int)level, factors.Length - 1)];
            }

            private void Finish()
            {
                this.Deactivate();
                this.map.DeleteActor((SagaDB.Actor.Actor)this.actor);
            }

            public override void CallBack(object o)
            {
                ClientManager.EnterCriticalArea();
                try
                {
                    if (this.path.Count <= this.count + 1)
                    {
                        this.Finish();
                    }
                    else
                    {
                        MapNode here = this.path[this.count];
                        MapNode next = this.path[this.count + 1];
                        int dx = next.x - here.x;
                        int dy = next.y - here.y;
                        short[] pos1 = new short[2]
                        {
                            SagaLib.Global.PosX8to16(here.x, this.map.Width),
                            SagaLib.Global.PosY8to16(here.y, this.map.Height)
                        };
                        this.map.MoveActor(Map.MOVE_TYPE.START, (SagaDB.Actor.Actor)this.actor, pos1, (ushort)0, this.actor.Speed);

                        // the wave's cell, the cells beside it and the cells in front of it (not behind)
                        List<SagaDB.Actor.Actor> targets = new List<SagaDB.Actor.Actor>();
                        foreach (SagaDB.Actor.Actor target in this.map.GetActorsArea(pos1[0], pos1[1], (short)150, (SagaDB.Actor.Actor)this.actor))
                        {
                            if (!Singleton<SkillHandler>.Instance.CheckValidAttackTarget(this.caster, target))
                                continue;
                            int tx = SagaLib.Global.PosX16to8(target.X, this.map.Width) - here.x;
                            int ty = SagaLib.Global.PosY16to8(target.Y, this.map.Height) - here.y;
                            if (tx * dx + ty * dy < 0)
                                continue;
                            targets.Add(target);
                        }

                        foreach (SagaDB.Actor.Actor target in targets)
                        {
                            try
                            {
                                this.Push(target, dx, dy);
                            }
                            catch (Exception ex)
                            {
                                Logger.ShowError(ex);
                            }
                        }
                        this.skill.affectedActors.Clear();
                        Singleton<SkillHandler>.Instance.MagicAttack(this.caster, targets, this.skill, this.element, this.factor);
                        this.map.SendEventToAllActorsWhoCanSeeActor(Map.EVENT_TYPE.SKILL, (MapEventArgs)this.skill, (SagaDB.Actor.Actor)this.actor, false);

                        ++this.count;
                        // walls and other unwalkable cells stop the wave
                        if (!Walkable(this.map, next.x, next.y))
                            this.Finish();
                    }
                }
                catch (Exception ex)
                {
                    Logger.ShowError(ex);
                    try
                    {
                        this.Finish();
                    }
                    catch
                    {
                    }
                }
                ClientManager.LeaveCriticalArea();
            }

            /// <summary>
            /// Moves the target one cell in the wave's direction, if that cell is walkable.
            /// </summary>
            private void Push(SagaDB.Actor.Actor target, int dx, int dy)
            {
                if (target.type == ActorType.MOB)
                {
                    MobEventHandler e = target.e as MobEventHandler;
                    // objects that never move (e.g. guardian symbols) are only hit
                    if (e != null && (e.AI.Mode.Symbol || e.AI.Mode.SymbolTrash))
                        return;
                }
                SkillHandler.ApplyAddition(target, (Addition)new 硬直(this.skill.skill, target, 400));
                int nx = SagaLib.Global.PosX16to8(target.X, this.map.Width) + dx;
                int ny = SagaLib.Global.PosY16to8(target.Y, this.map.Height) + dy;
                if (!Walkable(this.map, nx, ny))
                    return;
                short[] pos = new short[2]
                {
                    SagaLib.Global.PosX8to16((byte)nx, this.map.Width),
                    SagaLib.Global.PosY8to16((byte)ny, this.map.Height)
                };
                this.map.MoveActor(Map.MOVE_TYPE.START, target, pos, (ushort)500, this.actor.Speed, true);
                if (target.e is MobEventHandler)
                    ((MobEventHandler)target.e).AI.OnPathInterupt();
                else if (target.e is PetEventHandler)
                    ((PetEventHandler)target.e).AI.OnPathInterupt();
            }
        }
    }
}
